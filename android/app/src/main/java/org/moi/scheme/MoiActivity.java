package org.moi.scheme;

import android.view.HapticFeedbackConstants;
import android.util.Log;
import org.libsdl.app.SDLActivity;

public final class MoiActivity extends SDLActivity {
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
