package org.moi.scheme;

import android.app.Activity;
import android.content.res.AssetFileDescriptor;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.SurfaceTexture;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaMetadataRetriever;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.provider.DocumentsContract;
import android.provider.OpenableColumns;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;

// The SDL thread submits commands and reads snapshots. Only the main
// looper ever touches MediaPlayer, its callbacks, or its TextureView.
public final class Playback implements TextureView.SurfaceTextureListener {
    private static final Handler ui = new Handler(Looper.getMainLooper());
    private static volatile Playback current;
    private static final int LOADING=1, PAUSED=2, PLAYING=3, ENDED=4, FAILED=5;
    private final Activity owner;
    private volatile int state = LOADING;
    private volatile int time, duration, width, height;
    private int x, y, w, h;
    private MediaPlayer player;
    private TextureView view;
    private Surface surface;
    private AudioFocusRequest focus;
    private AudioManager audio;
    private float speed = 1;


    private Playback(Activity owner) { this.owner = owner; }
    // Provider queries can block. This runs independently of the UI player.
    public static byte[] metadata(Activity owner, byte[] raw, int side) {
        String path = new String(raw, StandardCharsets.UTF_8);
        if (side < 0) {
            try {
                String result = document((MoiActivity)owner, path, -side);
                return result == null ? null : result.getBytes(StandardCharsets.UTF_8);
            } catch (RuntimeException e) { return null; }
        }
        Uri uri = Uri.parse(path);
        if (!"content".equals(uri.getScheme())) return null;
        if (side > 0) return artwork(owner, uri, side);
        String[] columns = {OpenableColumns.DISPLAY_NAME};
        try {
            // Providers expose the root's name through its document, not the tree grant.
            if (DocumentsContract.isTreeUri(uri) && !DocumentsContract.isDocumentUri(owner, uri))
                uri = DocumentsContract.buildDocumentUriUsingTree(uri, DocumentsContract.getTreeDocumentId(uri));
            try (Cursor cursor = owner.getContentResolver().query(uri, columns, null, null, null)) {
                if (cursor != null && cursor.moveToFirst() && !cursor.isNull(0))
                    return cursor.getString(0).getBytes(StandardCharsets.UTF_8);
            }
        } catch (RuntimeException ignored) {
            // Access may have expired or the provider may not implement this column.
        }
        return null;
    }

    private static String directory(MoiActivity owner, Uri tree, boolean versioned) {
        if (!DocumentsContract.isTreeUri(tree)) return null;
        String id = DocumentsContract.isDocumentUri(owner, tree)
            ? DocumentsContract.getDocumentId(tree) : DocumentsContract.getTreeDocumentId(tree);
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id);
        String[] fields = {DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            OpenableColumns.DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE};
        Cursor listing;
        if (versioned) {
            String[] extended = {fields[0], fields[1], fields[2],
                DocumentsContract.Document.COLUMN_LAST_MODIFIED, OpenableColumns.SIZE};
            try {
                listing = owner.getContentResolver().query(children, extended, null, null, null);
            } catch (IllegalArgumentException | UnsupportedOperationException unsupported) {
                listing = owner.getContentResolver().query(children, fields, null, null, null);
            }
        } else listing = owner.getContentResolver().query(children, fields, null, null, null);
        StringBuilder out = new StringBuilder();
        try (Cursor cursor = listing) {
            if (cursor == null || cursor.getExtras().getBoolean(DocumentsContract.EXTRA_LOADING, false))
                return null;
            int modified = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED);
            int size = cursor.getColumnIndex(OpenableColumns.SIZE);
            while (cursor.moveToNext()) {
                String name = cursor.getString(1);
                if (cursor.isNull(0) || name == null || name.indexOf('\0') >= 0) continue;
                boolean dir = DocumentsContract.Document.MIME_TYPE_DIR.equals(cursor.getString(2));
                out.append(dir ? 'd' : 'f').append('\0')
                   .append(DocumentsContract.buildDocumentUriUsingTree(tree, cursor.getString(0)))
                   .append('\0').append(name).append('\0');
                if (versioned) {
                    boolean dated = !dir && modified >= 0 && !cursor.isNull(modified);
                    boolean sized = !dir && size >= 0 && !cursor.isNull(size);
                    if (dated) out.append(cursor.getLong(modified));
                    if (dated || sized) out.append(':');
                    if (sized) out.append(cursor.getLong(size));
                    out.append('\0');
                }
                if (out.length() >= 4194304) return null;
            }
        }
        return out.append('\0').toString();
    }

    private static String tags(MoiActivity owner, Uri uri) {
        if (!"content".equals(uri.getScheme())) return null;
        MediaMetadataRetriever reader = new MediaMetadataRetriever();
        try {
            reader.setDataSource(owner, uri);
            StringBuilder out = new StringBuilder();
            for (int field : new int[]{MediaMetadataRetriever.METADATA_KEY_TITLE,
                    MediaMetadataRetriever.METADATA_KEY_ARTIST, MediaMetadataRetriever.METADATA_KEY_ALBUM,
                    MediaMetadataRetriever.METADATA_KEY_DURATION}) {
                String value = reader.extractMetadata(field);
                if (value != null) out.append(value.replace('\0', ' '));
                out.append('\0');
            }
            return out.toString();
        } finally {
            try { reader.release(); } catch (Exception ignored) {}
        }
    }

    // A single document grant does not confer access to siblings. Resolve
    // names only inside the folder the user picked in the system dialog.
    private static String document(MoiActivity owner, String path, int mode) {
        if (mode == 3 || mode == 8) { owner.chooseMediaFolder(mode == 8); return "started"; }
        if (mode == 4) return owner.mediaFolder;
        if (mode == 5) {
            String result = owner.mediaTree.getAndSet(null);
            return "denied".equals(result) ? "cancel" : result;
        }
        if (mode == 6 || mode == 9) return directory(owner, Uri.parse(path), mode == 9);
        if (mode == 7) return tags(owner, Uri.parse(path));
        String[] parts = path.split("\n", 2);
        Uri base = Uri.parse(parts[0]);
        android.content.ContentResolver resolver = owner.getContentResolver();
        if (mode == 1) {
            resolver.takePersistableUriPermission(base, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION);
            return "retained";
        }
        if (parts.length != 2 || !DocumentsContract.isDocumentUri(owner, base)) return null;
        String id = DocumentsContract.getDocumentId(base);
        String[] components = parts[1].replace('\\', '/').split("/");
        if (components.length > 32) return null;
        for (android.content.UriPermission permission : resolver.getPersistedUriPermissions()) {
            Uri tree = permission.getUri();
            if (!permission.isReadPermission() || !DocumentsContract.isTreeUri(tree) ||
                !tree.getAuthority().equals(base.getAuthority())) continue;
            String root = DocumentsContract.getTreeDocumentId(tree);
            int slash = id.lastIndexOf('/');
            String parent = slash > 0 && id.startsWith(root + "/") ? id.substring(0,slash) : root;
            if (!contains(resolver, tree, parent, id)) continue;
            for (String part : components) {
                if (part.isEmpty() || part.equals(".")) continue;
                if (part.equals("..")) return null;
                parent = child(resolver, tree, parent, null, part);
                if (parent == null) return null;
            }
            return DocumentsContract.buildDocumentUriUsingTree(tree, parent).toString();
        }
        return null;
    }
    private static boolean contains(android.content.ContentResolver resolver, Uri tree, String parent, String id) {
        return child(resolver, tree, parent, id, null) != null;
    }
    private static String child(android.content.ContentResolver resolver, Uri tree, String parent,
                                String id, String name) {
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent);
        String[] fields = {DocumentsContract.Document.COLUMN_DOCUMENT_ID, OpenableColumns.DISPLAY_NAME};
        try (Cursor cursor = resolver.query(children, fields, null, null, null)) {
            while (cursor != null && cursor.moveToNext()) {
                if (id != null ? id.equals(cursor.getString(0)) : name.equalsIgnoreCase(cursor.getString(1)))
                    return cursor.getString(0);
            }
        }
        return null;
    }

    private static byte[] artwork(Activity owner, Uri uri, int side) {
        MediaMetadataRetriever reader = new MediaMetadataRetriever();
        Bitmap source = null, target = null;
        try {
            reader.setDataSource(owner, uri);
            byte[] data = reader.getEmbeddedPicture();
            if (data != null) {
                if (data.length > 16 * 1024 * 1024) return null;
                BitmapFactory.Options opts = new BitmapFactory.Options();
                opts.inJustDecodeBounds = true;
                BitmapFactory.decodeByteArray(data, 0, data.length, opts);
                int w = opts.outWidth, h = opts.outHeight;
                if (w < 1 || h < 1 || (long)w * h > 32000000) return null;
                opts.inJustDecodeBounds = false;
                opts.inSampleSize = 1;
                while (Math.max(w, h) / opts.inSampleSize > 2 * side) opts.inSampleSize *= 2;
                source = BitmapFactory.decodeByteArray(data, 0, data.length, opts);
            } else if (android.os.Build.VERSION.SDK_INT >= 27 &&
                       "yes".equals(reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO))) {
                source = reader.getScaledFrameAtTime(-1, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, side, side);
            }
            if (source == null) return null;
            int edge = Math.min(source.getWidth(), source.getHeight());
            int x = (source.getWidth() - edge) / 2, y = (source.getHeight() - edge) / 2;
            target = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888);
            Canvas canvas = new Canvas(target);
            canvas.drawColor(0xff171b24);
            canvas.drawBitmap(source, new Rect(x, y, x + edge, y + edge),
                new Rect(0, 0, side, side), new Paint(Paint.FILTER_BITMAP_FLAG));
            ByteBuffer rgba = ByteBuffer.allocate(4 * side * side);
            target.copyPixelsToBuffer(rgba);
            return rgba.array();
        } catch (RuntimeException ignored) {
            return null;
        } finally {
            if (source != null) source.recycle();
            if (target != null) target.recycle();
            try { reader.release(); } catch (Exception ignored) {}
        }
    }

    public static double call(Activity owner, int op, byte[] bytes, double value) {
        if (op == 18) {
            ui.post(() -> {
                if (owner == null || owner.isFinishing()) return;
                android.view.Window window = owner.getWindow();
                android.view.WindowManager.LayoutParams params = window.getAttributes();
                params.screenBrightness = value < 0 ? -1f : Math.max(.02f, (float)value);
                window.setAttributes(params);
            });
            return 1;
        }
        if (op == 12) {
            ui.post(() -> {
                if (owner != null && !owner.isFinishing())
                    owner.setRequestedOrientation(value != 0
                        ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        : android.content.pm.ActivityInfo.SCREEN_ORIENTATION_PORTRAIT);
            });
            return 1;
        }
        Playback p = current;
        if (op == 0 || op == 1) {
            if (p != null) ui.post(p::release);
            Playback next = op == 0 ? null : new Playback(owner);
            current = next;
            if (next != null) ui.post(() -> next.open(new String(bytes, StandardCharsets.UTF_8), value != 0));
            return 1;
        }
        if (p == null) return 0;
        switch (op) {
            case 6: return p.time / 1000.0;
            case 7: return p.duration / 1000.0;
            case 8: return p.state;
            case 9: return p.width;
            case 10: return p.height;
            default:
                if (p.state == FAILED) return 0;
                ui.post(() -> p.apply(op, value));
                return 1;
        }
    }

    private void open(String path, boolean asset) {
        if (current != this) return;
        try {
            player = new MediaPlayer();
            AudioAttributes attrs = new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build();
            player.setAudioAttributes(attrs);
            audio = owner.getSystemService(AudioManager.class);
            focus = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attrs).setOnAudioFocusChangeListener(change -> {
                    if (change < 0 && state == PLAYING) apply(3, 0);
                }, ui).build();
            player.setOnErrorListener((mp, what, extra) -> { fail(); return true; });
            player.setOnVideoSizeChangedListener((mp, a, b) -> { width = a; height = b; });
            player.setOnPreparedListener(mp -> {
                if (current != this) return;
                duration = Math.max(0, mp.getDuration());
                width = mp.getVideoWidth(); height = mp.getVideoHeight();
                state = PAUSED;
            });
            player.setOnCompletionListener(mp -> {
                if (current == this && state != FAILED) {
                    state = ENDED;
                    time = duration;
                    audio.abandonAudioFocusRequest(focus);
                }
            });
            if (asset) {
                try (AssetFileDescriptor fd = owner.getAssets().openFd(path)) {
                    player.setDataSource(fd);
                }
            } else {
                Uri uri = Uri.parse(path);
                if (!"content".equals(uri.getScheme())) throw new IllegalArgumentException();
                player.setDataSource(owner, uri);
            }
            player.prepareAsync();
        } catch (Exception e) { fail(); }
    }

    private final Runnable clock = new Runnable() {
        public void run() {
            if (current != Playback.this || state != PLAYING) return;
            try { time = player.getCurrentPosition(); ui.postDelayed(this, 40); }
            catch (RuntimeException e) { fail(); }
        }
    };

    private void apply(int op, double value) {
        if (current != this || player == null || state == FAILED || state == LOADING) return;
        try {
            switch (op) {
                case 2:
                    if (audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return;
                    player.start();
                    state = PLAYING;
                    if (speed != 1) apply(11, speed);
                    ui.removeCallbacks(clock); clock.run();
                    break;
                case 3:
                    if (state == PLAYING) {
                        player.pause();
                        time = player.getCurrentPosition();
                        state = PAUSED;
                        audio.abandonAudioFocusRequest(focus);
                    }
                    break;
                case 4:
                    time = (int)(value * 1000);
                    if (state == ENDED) state = PAUSED;
                    player.seekTo(time, MediaPlayer.SEEK_CLOSEST);
                    break;
                case 5: player.setVolume((float)value, (float)value); break;
                case 11:
                    speed = (float)value;
                    if (state == PLAYING) player.setPlaybackParams(player.getPlaybackParams().setSpeed(speed));
                    break;
            }
        } catch (RuntimeException e) { fail(); }
    }

    public static void display(int x, int y, int w, int h) {
        Playback p = current;
        if (p == null || (p.x == x && p.y == y && p.w == w && p.h == h)) return;
        p.x=x; p.y=y; p.w=w; p.h=h;
        ui.post(() -> p.layout(x,y,w,h));
    }

    private void layout(int x, int y, int w, int h) {
        if (current != this || player == null || state == FAILED) return;
        boolean visible = w > 0 && h > 0;
        if (!visible && view == null) return;
        FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(
            Math.max(1,w), Math.max(1,h), Gravity.TOP | Gravity.LEFT);
        params.leftMargin = x; params.topMargin = y;
        if (view == null) {
            view = new TextureView(owner);
            view.setSurfaceTextureListener(this);
            view.setKeepScreenOn(true);
            view.setImportantForAccessibility(TextureView.IMPORTANT_FOR_ACCESSIBILITY_NO);
            ((ViewGroup)owner.findViewById(android.R.id.content)).addView(view, params);
        } else view.setLayoutParams(params);
        view.setAlpha(visible ? 1f : 0f);
    }

    public void onSurfaceTextureAvailable(SurfaceTexture texture, int w, int h) {
        if (current != this || player == null) return;
        try {
            surface = new Surface(texture);
            player.setSurface(surface);
            if (state == PAUSED) player.seekTo(time, MediaPlayer.SEEK_CLOSEST);
        } catch (RuntimeException e) { fail(); }
    }
    public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        if (player != null) player.setSurface(null);
        if (surface != null) surface.release();
        surface = null;
        return true;
    }
    public void onSurfaceTextureUpdated(SurfaceTexture texture) {}
    public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int w, int h) {}
    private void fail() { state = FAILED; release(); }
    private void release() {
        ui.removeCallbacks(clock);
        if (focus != null) audio.abandonAudioFocusRequest(focus);
        if (player != null) { player.release(); player = null; }
        if (view != null) {
            if (view.getParent() != null) ((ViewGroup)view.getParent()).removeView(view);
            view = null;
        }
        if (surface != null) { surface.release(); surface = null; }
    }
}
