package demo.ocean;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import org.moi.scheme.MoiView;

public final class Tile implements MoiView {
    private Button button;
    private Channel channel;

    public static void initialize(android.app.Application app) {
        androidx.startup.AppInitializer.getInstance(app);
        Log.i("Demo", "ocean initialized");
    }

    public View mount(Activity owner, Channel sink) {
        channel = sink;
        button = new Button(owner);
        configurationChanged(owner.getResources().getConfiguration());
        button.setOnClickListener(v -> sink.emit("tap", "ocean"));
        Log.i("Demo", "ocean mounted");
        new Handler(Looper.getMainLooper()).postDelayed(() -> sink.onUi(() -> {
            sink.ready(true);
            sink.emit("loaded", "ocean");
        }), 250);
        return button;
    }

    public void configurationChanged(android.content.res.Configuration config) {
        float dp = config.densityDpi / 160f;
        button.setLayoutParams(new FrameLayout.LayoutParams(Math.round(320 * dp), Math.round(50 * dp)));
    }
    public void update(String settings, boolean rtl) {
        boolean night = "night".equals(settings);
        button.setText((rtl ? "آزمون" : "Tap") + " · ocean");
        button.setTextColor(night ? 0xffffffff : 0xff102120);
        button.setBackgroundColor(night ? 0xff214475 : 0xffb1d5fe);
    }
    public void pause() { Log.i("Demo", "ocean paused"); }
    public void resume() { Log.i("Demo", "ocean resumed"); }
    public void close() {
        button.setOnClickListener(null);
        button = null;
        Channel expired = channel;
        Log.i("Demo", "ocean closed");
        new Handler(Looper.getMainLooper()).postDelayed(() ->
            Log.i("Demo", "Late accepted " + expired.emit("late", "stale")), 100);
    }
}
