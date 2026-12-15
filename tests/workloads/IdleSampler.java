// Only copied into the temporary Daybreak benchmark. Survives USB disconnection.
package org.moi.scheme;

import android.app.Activity;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.Handler;
import android.os.SystemClock;
import android.view.WindowManager;
import java.io.File;
import java.io.IOException;
import java.io.PrintWriter;

final class IdleSampler implements Runnable {
    private final Activity host;
    private final BatteryManager battery;
    private final Handler timer;
    private final PrintWriter log;
    private static native int waitLimit(int ms);
    private long unplugged, start;
    private int index;
    private static final int[] LIMITS = {100, 500, 500, 100};

    IdleSampler(Activity host) {
        this.host = host;
        battery = host.getSystemService(BatteryManager.class);
        timer = new Handler(host.getMainLooper());
        host.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        try {
            log = new PrintWriter(new File(host.getExternalFilesDir(null), "idle.csv"));
        } catch (IOException e) { throw new IllegalStateException(e); }
        log.println("interval,limit_ms,elapsed_ms,waits,current_uA,voltage_mV,charge_uAh,temp_tenths_C");
        timer.postDelayed(this, 2000);
    }

    private void end(String result) {
        log.println(result);
        log.close();
        host.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        android.widget.Toast.makeText(host, result + " - reconnect USB", android.widget.Toast.LENGTH_LONG).show();
    }

    @Override public void run() {
        long now = SystemClock.elapsedRealtime();
        Intent status = host.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (host.isDestroyed() || status == null) { end("Interrupted"); return; }
        if (status.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1) != 0) {
            if (unplugged != 0) { end("Power restored early"); return; }
        } else {
            if (!host.hasWindowFocus()) { end("Lost focus"); return; }
            if (unplugged == 0) unplugged = now;
            if (now - unplugged >= 15000) {
                if (start == 0) {
                    start = now;
                    waitLimit(LIMITS[index]);
                }
                long elapsed = now - start;
                log.println(index + "," + LIMITS[index] + "," + elapsed + "," + waitLimit(0) + ","
                    + battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW) + ","
                    + status.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) + ","
                    + battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER) + ","
                    + status.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0));
                if (elapsed >= 60000) {
                    log.flush();
                    if (++index == LIMITS.length) { end("Complete"); return; }
                    start = 0;
                }
            }
        }
        timer.postDelayed(this, 2000);
    }
}
