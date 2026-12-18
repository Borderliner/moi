package org.moi.scheme;

import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Rect;
import android.view.WindowInsets;
import android.view.Window;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.View;
import android.graphics.Typeface;
import android.text.BoringLayout;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.os.Build;
import android.os.Bundle;
import android.view.HapticFeedbackConstants;
import android.util.Log;
import android.util.LruCache;
import org.libsdl.app.SDLActivity;

public final class MoiActivity extends SDLActivity {
    interface Factory { Host attach(MoiActivity owner, View surface); }
    interface Host {
        void replace(byte[] scene);
        void changed(android.content.res.Configuration config);
        void active(boolean foreground);
        void layout();
        void close();
    }
    private Host embedded;
    private byte[] pendingViews;
    private boolean queuedViews;
    private boolean closedViews;

    // Called from SDL. Coalesce layout snapshots while Android is busy.
    public synchronized void publishViews(byte[] scene) {
        if (closedViews) return;
        pendingViews = scene;
        if (!queuedViews) {
            queuedViews = true;
            runOnUiThread(this::deliverViews);
        }
    }
    private void deliverViews() {
        byte[] next;
        synchronized (this) {
            queuedViews = false;
            if (embedded == null || pendingViews == null) return;
            next = pendingViews;
            pendingViews = null;
        }
        embedded.replace(next);
    }
    @Override protected void onStart() {
        super.onStart();
        if (embedded == null && mSurface != null && getApplication() instanceof Factory) {
            embedded = ((Factory)getApplication()).attach(this, mSurface);
            deliverViews();
        }
    }
    @Override protected void onResume() {
        super.onResume();
        if (embedded != null) embedded.active(true);
    }
    @Override public void onConfigurationChanged(android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        if (embedded != null) embedded.changed(config);
    }
    @Override protected void onPause() {
        if (embedded != null) embedded.active(false);
        super.onPause();
    }
    // Keep the numeric keys in sync with MoiPreference in platform.h.
    public double systemPreference(int kind) {
        android.content.res.Configuration config = getResources().getConfiguration();
        switch (kind) {
            case 0:
                switch (config.uiMode & android.content.res.Configuration.UI_MODE_NIGHT_MASK) {
                    case android.content.res.Configuration.UI_MODE_NIGHT_YES: return 2;
                    case android.content.res.Configuration.UI_MODE_NIGHT_NO: return 1;
                    default: return 0;
                }
            case 2:
                if (Build.VERSION.SDK_INT >= 34) {
                    android.app.UiModeManager manager = getSystemService(android.app.UiModeManager.class);
                    return manager != null && manager.getContrast() > 0 ? 1 : 0;
                }
                return 0;
            case 4: return config.fontScale;
            default: return 0;
        }
    }

    public byte[] readHtml() {
        android.content.ClipData clip = getSystemService(android.content.ClipboardManager.class).getPrimaryClip();
        if (clip == null || clip.getItemCount() == 0) return null;
        String html = clip.getItemAt(0).getHtmlText();
        return html == null ? null : html.getBytes(java.nio.charset.StandardCharsets.UTF_8);
    }

    public int systemAction(int op, int id, byte[] first, byte[] second) {
        String a = new String(first, java.nio.charset.StandardCharsets.UTF_8);
        String b = new String(second, java.nio.charset.StandardCharsets.UTF_8);
        if (op == 0) {
            getSystemService(android.content.ClipboardManager.class).setPrimaryClip(
                android.content.ClipData.newHtmlText("", a, b));
            return 1;
        }
        if (op == 5) {
            if (!sharing.compareAndSet(false, true)) return 4;
            runOnUiThread(() -> openShare(a, b));
            return 1;
        }
        android.app.NotificationManager manager = getSystemService(android.app.NotificationManager.class);
        if (manager == null) return 0;
        if (op == 4) {
            manager.cancel("moi", id);
            return 1;
        }
        String channel = "moi.alerts";
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS")
                != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            return op == 1 ? 3 : 2;
        }
        android.app.NotificationChannel current = manager.getNotificationChannel(channel);
        if (!manager.areNotificationsEnabled() ||
                (current != null && current.getImportance() == android.app.NotificationManager.IMPORTANCE_NONE))
            return 2;
        if (op == 1) return 1;
        if (op == 3) {
            if (current == null)
                manager.createNotificationChannel(new android.app.NotificationChannel(
                    channel, "Notifications", android.app.NotificationManager.IMPORTANCE_DEFAULT));
            Intent open = new Intent(this, MoiActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            android.app.PendingIntent tap = android.app.PendingIntent.getActivity(this, id, open,
                    android.app.PendingIntent.FLAG_IMMUTABLE | android.app.PendingIntent.FLAG_UPDATE_CURRENT);
            try {
                manager.notify("moi", id, new android.app.Notification.Builder(this, channel)
                    .setSmallIcon(getApplicationInfo().icon).setContentTitle(a).setContentText(b)
                    .setStyle(new android.app.Notification.BigTextStyle().bigText(b))
                    .setContentIntent(tap).setAutoCancel(true).build());
                return 1;
            } catch (SecurityException denied) { return 2; }
        }
        return 0;
    }

    private static final int SHARE_TEXT = 0x4d51;
    private static native void shareResult(int result);
    private final java.util.concurrent.atomic.AtomicBoolean sharing = new java.util.concurrent.atomic.AtomicBoolean();
    private android.content.BroadcastReceiver selection;
    private android.app.PendingIntent selected;

    private void finishShare(int result) {
        if (selection != null) unregisterReceiver(selection);
        if (selected != null) selected.cancel();
        selection = null;
        selected = null;
        if (sharing.getAndSet(false) && !isDestroyed() && result >= 0) shareResult(result);
    }

    private void openShare(String title, String text) {
        if (isFinishing() || isDestroyed()) { finishShare(0); return; }
        Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain")
            .putExtra(Intent.EXTRA_SUBJECT, title).putExtra(Intent.EXTRA_TEXT, text);
        // Only learn that the user chose something. No receiving app identity is needed.
        String action = getPackageName() + ".selected." + java.util.UUID.randomUUID();
        android.content.BroadcastReceiver receiver = new android.content.BroadcastReceiver() {
            @Override public void onReceive(android.content.Context c, Intent i) {
                if (action.equals(i.getAction())) finishShare(1);
            }
        };
        try {
            android.content.IntentFilter filter = new android.content.IntentFilter(action);
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, RECEIVER_NOT_EXPORTED);
            else registerReceiver(receiver, filter);
            selection = receiver;
            selected = android.app.PendingIntent.getBroadcast(this, 0,
                new Intent(action).setPackage(getPackageName()),
                android.app.PendingIntent.FLAG_IMMUTABLE | android.app.PendingIntent.FLAG_ONE_SHOT);
            startActivityForResult(Intent.createChooser(send, title, selected.getIntentSender()), SHARE_TEXT);
        } catch (RuntimeException unavailable) { finishShare(0); }
    }

    @Override protected void onDestroy() {
        synchronized (this) { closedViews = true; pendingViews = null; }
        if (embedded != null) { embedded.close(); embedded = null; }
        finishShare(-1);
        super.onDestroy();
    }

    private volatile boolean initialWindowedStyle;
    private MoiAccessibility accessibility;
    private final MoiDocuments documents = new MoiDocuments(this);

    public byte[] documentRequest(int operation, byte[] input, byte[] data, int argument) {
        return documents.request(operation, input, data, argument);
    }

    public void requestOrientation(int mode) {
        runOnUiThread(() -> {
            if (isFinishing() || isDestroyed()) return;
            int request = mode == 1 ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                : mode == 2 ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                : android.content.pm.ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED;
            setRequestedOrientation(request);
        });
    }

    // Called on the SDL thread only for apps opting into system bar styling.
    public void systemBars(int darkIcons) {
        runOnUiThread(() -> {
            if (isFinishing() || isDestroyed()) return;
            Window window = getWindow();
            boolean status = (darkIcons & 1) != 0;
            boolean navigation = (darkIcons & 2) != 0;
            if (Build.VERSION.SDK_INT >= 30) {
                window.setDecorFitsSystemWindows(false);
                // moi already moves the editor above the IME. Panning to
                // SDL's hidden input view would shift the surface twice.
                window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING);
                window.setStatusBarColor(0);
                window.setNavigationBarColor(0);
                window.setNavigationBarContrastEnforced(false);
                WindowInsetsController controller = window.getInsetsController();
                if (controller != null) {
                    int top = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS;
                    int bottom = WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
                    controller.setSystemBarsAppearance(
                            (status ? top : 0) | (navigation ? bottom : 0), top | bottom);
                }
            } else {
                // SDL's surface supplies system insets starting at API 30.
                // Keep controls clear of the bars on older devices.
                View decor = window.getDecorView();
                int top = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR;
                int bottom = View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
                window.setStatusBarColor(status ? 0xffffffff : 0xff000000);
                window.setNavigationBarColor(navigation ? 0xffffffff : 0xff000000);
                decor.setSystemUiVisibility((decor.getSystemUiVisibility() & ~(top | bottom))
                        | (status ? top : 0) | (navigation ? bottom : 0));
            }
        });
    }

    static native boolean progressAction(int id, float value);
    static native boolean scrollAction(int id, boolean forward);
    static native boolean controlAction(int id, boolean activate);

    private static native boolean windowInsets(int[] edges);
    private int[] previousInsets;

    // Root insets cover the window. Subtract any space the host has
    // already reserved outside SDL's surface, including a resized IME.
    @android.annotation.TargetApi(30)
    private static void collectInsets(View surface, WindowInsets insets, int[] result) {
        View root = surface.getRootView();
        int[] point = new int[2];
        surface.getLocationInWindow(point);
        int right = root.getWidth() - point[0] - surface.getWidth();
        int bottom = root.getHeight() - point[1] - surface.getHeight();
        int[] types = { WindowInsets.Type.systemBars(), WindowInsets.Type.displayCutout(),
                WindowInsets.Type.systemGestures(), WindowInsets.Type.ime() };
        for (int i = 0; i < types.length; i++) {
            android.graphics.Insets edges = insets.getInsets(types[i]);
            int offset = 2 + i * 4;
            result[offset] = Math.max(0, edges.left - point[0]);
            result[offset + 1] = Math.max(0, edges.top - point[1]);
            result[offset + 2] = Math.max(0, edges.right - right);
            result[offset + 3] = Math.max(0, edges.bottom - bottom);
        }
        result[1] = 15;
    }

    // SDL can keep a full-size surface when Android overlays its keyboard.
    // Send the bottom edge in surface coordinates without resizing the view.
    private void updateWindowInsets(View surface) {
        if (embedded != null) embedded.layout();
        int[] edges = new int[19];
        edges[18] = surface.getResources().getDisplayMetrics().densityDpi;
        Rect frame = new Rect();
        surface.getWindowVisibleDisplayFrame(frame);
        int[] location = new int[2];
        surface.getLocationOnScreen(location);
        int bottom = frame.bottom - location[1];
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsets insets = surface.getRootWindowInsets();
            if (insets != null) collectInsets(surface, insets, edges);
            if (insets != null && insets.isVisible(WindowInsets.Type.ime())) {
                bottom = Math.min(bottom, surface.getHeight() - edges[17]);
            } else bottom = 0;
        } else if (bottom >= surface.getHeight() * .85f) bottom = 0;
        if (bottom < 0 || bottom >= surface.getHeight()) bottom = 0;
        edges[0] = bottom;
        if (bottom > 0) edges[17] = Math.max(edges[17], surface.getHeight() - bottom);
        if (!java.util.Arrays.equals(previousInsets, edges) && windowInsets(edges)) {
            previousInsets = edges;
        }
    }

    public void publishControls(int[] data, String[] strings) {
        runOnUiThread(() -> {
            if (isFinishing() || isDestroyed() || mSurface == null) return;
            if (accessibility == null) {
                View surface = mSurface;
                accessibility = new MoiAccessibility(surface);
                surface.getViewTreeObserver().addOnGlobalLayoutListener(() -> updateWindowInsets(surface));
                if (Build.VERSION.SDK_INT >= 30) {
                    // Insets can change without another layout in adjustNothing.
                    // Leave SDL's own surface listener in charge of the safe area.
                    View content = findViewById(android.R.id.content);
                    content.setOnApplyWindowInsetsListener((view, insets) -> {
                        surface.post(() -> updateWindowInsets(surface));
                        return view.onApplyWindowInsets(insets);
                    });
                }
                updateWindowInsets(surface);
            }
            accessibility.replace(data, strings);
        });
    }

    private static native void queueLink(String uri);

    private static native void queueDocument(byte[] utf8);

    private void receiveLink(Intent intent) {
        if (intent == null || !Intent.ACTION_VIEW.equals(intent.getAction())) return;
        // Never accept a raw path or network URL from another app.
        if ("content".equals(intent.getScheme())) {
            android.net.Uri uri = intent.getData();
            String allowed = getString(R.string.moi_file_types);
            String type = intent.getType();
            if (allowed.isEmpty() || uri == null || uri.getAuthority() == null ||
                    (intent.getFlags() & Intent.FLAG_GRANT_READ_URI_PERMISSION) == 0 ||
                    checkUriPermission(uri, android.os.Process.myPid(), android.os.Process.myUid(),
                            Intent.FLAG_GRANT_READ_URI_PERMISSION) != android.content.pm.PackageManager.PERMISSION_GRANTED)
                return;
            if (type == null) {
                try { type = getContentResolver().getType(uri); }
                catch (RuntimeException denied) { return; }
            }
            if (type != null && java.util.Arrays.asList(allowed.split(",")).contains(type)) {
                queueDocument(uri.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8));
            }
            return;
        }
        String scheme = getString(R.string.moi_link_scheme);
        if (!scheme.isEmpty() && scheme.equals(intent.getScheme())) {
            queueLink(intent.getDataString());
        }
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        receiveLink(intent);
    }

    // Keep sibling grants separate from catalog selections, including
    // results delivered to a new Activity after background process death.
    private static final int GRANT_FOLDER = 0x4d4f, PICK_TREE = 0x4d50;
    private volatile String folderGrant;
    private final java.util.concurrent.atomic.AtomicReference<String> selectedTree =
        new java.util.concurrent.atomic.AtomicReference<>();

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == SHARE_TEXT) {
            // The chooser can report RESULT_CANCELED even for a selection.
            android.content.BroadcastReceiver current = selection;
            getWindow().getDecorView().postDelayed(() -> {
                if (current != null && current == selection) finishShare(resultCode == RESULT_OK ? 1 : 2);
            }, 250);
            return;
        }
        if (documents.receive(requestCode, resultCode, data)) return;
        if (requestCode != GRANT_FOLDER && requestCode != PICK_TREE) {
            super.onActivityResult(requestCode, resultCode, data);
            return;
        }
        String result = "cancel";
        if (resultCode == RESULT_OK && data != null && data.getData() != null) {
            try {
                getContentResolver().takePersistableUriPermission(data.getData(), Intent.FLAG_GRANT_READ_URI_PERMISSION);
                result = requestCode == PICK_TREE ? data.getData().toString() : "ready";
            } catch (SecurityException ignored) { result = "denied"; }
        }
        if (requestCode == PICK_TREE) selectedTree.set(result);
        else folderGrant = result;
    }

    public String folderGrantResult() { return folderGrant; }
    public String takeSelectedTree() { return selectedTree.getAndSet(null); }

    public void chooseDocumentFolder(boolean tree) {
        if (tree) selectedTree.set(null);
        else folderGrant = null;
        runOnUiThread(() -> {
            try { startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), tree ? PICK_TREE : GRANT_FOLDER); }
            catch (RuntimeException e) {
                if (tree) selectedTree.set("denied");
                else folderGrant = "denied";
            }
        });
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (state == null) receiveLink(getIntent());
        // SDL 3.4.22 already requested windowed mode in onCreate.
        initialWindowedStyle = Build.VERSION.SDK_INT >= 35 && !mFullscreenModeActive;
    }

    @Override
    protected boolean sendCommand(int command, Object data) {
        if (command == COMMAND_CHANGE_WINDOW_STYLE && initialWindowedStyle) {
            // SDL may repeat the initial request when creating the GLES
            // surface. Each duplicate waits 500 ms for a resize that never
            // occurs on an edge-to-edge display. Forward real mode changes.
            if (Integer.valueOf(0).equals(data) && !mFullscreenModeActive) return true;
            initialWindowedStyle = false;
        }
        return super.sendCommand(command, data);
    }

    // Private to this activity's SDL thread. Opening a sheet can measure and
    // draw several dozen labels before the first few frames are presented.
    private final LruCache<String, TextPaint> paints = new LruCache<>(24);
    private final LruCache<String, StaticLayout> measuredLines = new LruCache<>(8);

    private TextPaint textPaint(String font, int pixels, int weight) {
        String key = pixels + ":" + weight + ":" + font;
        TextPaint cached = paints.get(key);
        if (cached != null) return cached;
        Typeface face = font.isEmpty() ? Typeface.DEFAULT : Typeface.createFromAsset(getAssets(), font);
        if (weight != 400) {
            if (Build.VERSION.SDK_INT >= 28) face = Typeface.create(face, weight, false);
            else if (weight == 500 && font.isEmpty()) face = Typeface.create("sans-serif-medium", Typeface.NORMAL);
            else if (weight >= 600) face = Typeface.create(face, Typeface.BOLD);
        }
        TextPaint paint = new TextPaint(TextPaint.ANTI_ALIAS_FLAG | TextPaint.SUBPIXEL_TEXT_FLAG);
        paint.setColor(0xffffffff);
        paint.setTextSize(pixels);
        paint.setTypeface(face);
        paints.put(key, paint);
        return paint;
    }

    private StaticLayout shapeLine(String text, TextPaint paint) {
        int line = Math.max(1, (int)Math.ceil(Layout.getDesiredWidth(text, paint)));
        return StaticLayout.Builder.obtain(text, 0, text.length(), paint, line)
                .setIncludePad(true).build();
    }

    public double[] textStops(String text, String font, int pixels) {
        StaticLayout layout = shapeLine(text, textPaint(font, pixels, 400));
        int pad = 1 + pixels / 8;
        double[] out = new double[2 * text.length() + 2];
        out[0] = layout.getWidth() + 2*pad;
        out[1] = layout.getHeight() + 2*pad;
        boolean rtl = layout.getParagraphDirection(0) < 0;
        for (int i = 0; i < text.length(); ++i) {
            // At a directional boundary the two logical neighbors may
            // be on opposite visual sides of a run.
            boolean secondary = layout.isRtlCharAt(i) != rtl;
            out[2*i+2] = pad + (secondary ? layout.getSecondaryHorizontal(i)
                                          : layout.getPrimaryHorizontal(i));
            out[2*i+3] = pad + (secondary ? layout.getSecondaryHorizontal(i+1)
                                          : layout.getPrimaryHorizontal(i+1));
        }
        return out;
    }

    public int[] renderText(String text, String font, int pixels, int weight, int foreground, boolean measureOnly) {
        // Keep short measurements through fit-text's ellipsis search. Once
        // painted, the native texture cache owns subsequent draws.
        TextPaint paint = textPaint(font, pixels, weight);
        BoringLayout.Metrics metrics = BoringLayout.isBoring(text, paint);
        StaticLayout layout = null;
        int line, height;
        if (metrics != null) {
            line = Math.max(1, metrics.width);
            height = metrics.bottom - metrics.top;
        } else {
            String key = text.length() <= 256 ? pixels + ":" + weight + ":" + font.length() + ":" + font + text : null;
            layout = key == null ? null : measuredLines.remove(key);
            if (layout == null) layout = shapeLine(text, paint);
            if (measureOnly && key != null) measuredLines.put(key, layout);
            line = layout.getWidth();
            height = layout.getHeight();
        }
        int pad = 1 + pixels / 8;
        int w = line + 2 * pad;
        int h = height + 2 * pad;
        if (measureOnly) return new int[]{w, h};
        if (line > 8192 || height > 4096 || w * h > 2097152) return null;
        Bitmap image = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        // A measured layout can outlive its entry in the paint cache.
        TextPaint ink = layout == null ? paint : layout.getPaint();
        int previous = ink.getColor();
        try {
            ink.setColor(0xff000000 | foreground);
            Canvas canvas = new Canvas(image);
            canvas.translate(pad, pad);
            if (layout != null) layout.draw(canvas);
            else canvas.drawText(text, 0, -metrics.top, paint);
            int[] data = new int[w * h + 2];
            data[0] = w;
            data[1] = h;
            image.getPixels(data, 2, w, 0, 0, w, h);
            return data;
        } finally {
            ink.setColor(previous);
            image.recycle();
        }
    }

    // Called via JNI on SDL's thread. Android owns view access on the UI thread.
    public void tapFeedback() {
        runOnUiThread(() -> {
            if (!isFinishing() && !isDestroyed() && hasWindowFocus()) {
                boolean accepted = getWindow().getDecorView()
                    .performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
                Log.d("Moi", "haptic requested, accepted=" + accepted);
            }
        });
    }
}
