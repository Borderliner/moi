package org.moi.scheme;

import android.app.Activity;
import android.content.res.AssetFileDescriptor;
import android.database.Cursor;
import android.graphics.SurfaceTexture;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.provider.OpenableColumns;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.ViewGroup;
import android.widget.FrameLayout;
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
    public static byte[] displayName(Activity owner, byte[] raw) {
        Uri uri = Uri.parse(new String(raw, StandardCharsets.UTF_8));
        if (!"content".equals(uri.getScheme())) return null;
        String[] columns = {OpenableColumns.DISPLAY_NAME};
        try (Cursor cursor = owner.getContentResolver().query(uri, columns, null, null, null)) {
            if (cursor != null && cursor.moveToFirst() && !cursor.isNull(0))
                return cursor.getString(0).getBytes(StandardCharsets.UTF_8);
        } catch (RuntimeException ignored) {
            // Access may have expired or the provider may not implement this column.
        }
        return null;
    }

    public static double call(Activity owner, int op, byte[] bytes, double value) {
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
