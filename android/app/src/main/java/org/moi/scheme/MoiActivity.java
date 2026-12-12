package org.moi.scheme;

import android.os.Build;
import android.os.Bundle;
import android.view.HapticFeedbackConstants;
import android.util.Log;
import org.libsdl.app.SDLActivity;

public final class MoiActivity extends SDLActivity {
    private volatile boolean initialWindowedStyle;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        // SDL 3.4.22 already requested windowed mode in onCreate.
        initialWindowedStyle = Build.VERSION.SDK_INT >= 35 && !mFullscreenModeActive;
    }

    @Override
    protected boolean sendCommand(int command, Object data) {
        if (command == COMMAND_CHANGE_WINDOW_STYLE && initialWindowedStyle) {
            initialWindowedStyle = false;
            // On edge-to-edge displays the surface can stay display-sized.
            // Repeating the initial request then waits 500 ms for a resize.
            if (Integer.valueOf(0).equals(data) && !mFullscreenModeActive) return true;
        }
        return super.sendCommand(command, data);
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
