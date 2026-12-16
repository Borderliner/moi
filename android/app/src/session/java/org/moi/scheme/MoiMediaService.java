package org.moi.scheme;

import android.app.*;
import android.content.*;
import android.graphics.Bitmap;
import android.media.*;
import android.media.session.*;
import android.os.*;
import android.util.Log;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.ArrayBlockingQueue;

// A foreground companion to the app's one decoder. The service publishes
// transport state. Only the application's update function changes playback.
public final class MoiMediaService extends Service {
    private static final String CHANNEL = "moi.playback";
    private static final int NOTICE = 0x4d50;
    private static final int PLAY = 1, PAUSE = 2, PREVIOUS = 3, NEXT = 4, STOP = 5, SEEK = 100;
    private static final AudioAttributes ATTRIBUTES = new AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static final ArrayBlockingQueue<Long> commands = new ArrayBlockingQueue<>(32);
    private static final AudioFocusRequest FOCUS = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(ATTRIBUTES).setWillPauseWhenDucked(false)
        .setOnAudioFocusChangeListener(change -> {
            // The OS ducks music for short sounds, including the screen
            // lock chime. Only an interruption should stop the decoder.
            if (change == AudioManager.AUDIOFOCUS_LOSS ||
                change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) command(PAUSE);
        }, MAIN).build();

    private static void command(long value) {
        if (!commands.offer(value)) {
            commands.poll();
            commands.offer(value);
        }
    }

    private static final class Track {
        final String key, title, artist, album;
        final long duration, position, time;
        final float rate;
        Track(byte[] data, double seconds, double at, double speed) {
            String[] fields = new String(data, StandardCharsets.UTF_8).split("\0", -1);
            key = fields[0];
            title = fields[1];
            artist = fields[2];
            album = fields[3];
            duration = (long)(seconds * 1000);
            position = (long)(at * 1000);
            rate = (float)speed;
            time = SystemClock.elapsedRealtime();
        }
    }

    // Everything below except call() runs on the main looper.
    private static MoiMediaService service;
    private static Track current;
    private static Bitmap art;
    private static boolean starting;
    private MediaSession session;
    private PowerManager.WakeLock wake;
    private boolean foreground;
    private final BroadcastReceiver unplugged = new BroadcastReceiver() {
        public void onReceive(Context context, Intent intent) {
            if (AudioManager.ACTION_AUDIO_BECOMING_NOISY.equals(intent.getAction())) command(PAUSE);
        }
    };

    public static long call(Activity activity, int op, byte[] bytes, double a, double b, double c) {
        if (op == 5) {
            Long next = commands.poll();
            return next == null ? 0 : next;
        }
        if (op == 7) {
            activity.runOnUiThread(() -> activity.moveTaskToBack(true));
            return 1;
        }
        Context context = activity.getApplicationContext();
        AudioManager audio = context.getSystemService(AudioManager.class);
        if (op == 1) return audio.requestAudioFocus(FOCUS) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED ? 1 : 0;
        if (op == 4) {
            commands.clear();
            audio.abandonAudioFocusRequest(FOCUS);
            MAIN.post(() -> {
                current = null;
                art = null;
                if (service != null) service.finishPlayback();
            });
            return 1;
        }
        if (op == 6) {
            // Scale away from the UI thread before crossing the system
            // binder. The source bytes are already a private JNI copy.
            int side = (int)a;
            int edge = Math.min(256, side);
            int[] argb = new int[edge * edge];
            for (int y = 0; y < edge; y++) for (int x = 0; x < edge; x++) {
                int i = (y * side / edge * side + x * side / edge) * 4;
                argb[y * edge + x] = (bytes[i+3] << 24) | ((bytes[i] & 255) << 16)
                    | ((bytes[i+1] & 255) << 8) | (bytes[i+2] & 255);
            }
            Bitmap image = Bitmap.createBitmap(argb, edge, edge, Bitmap.Config.ARGB_8888);
            MAIN.post(() -> {
                if (current != null) {
                    art = image;
                    if (service != null && !starting) service.publish();
                }
            });
            return 1;
        }
        if (op != 2 && op != 3) return 0;
        if (op == 3) audio.abandonAudioFocusRequest(FOCUS);
        Track track = new Track(bytes, a, b, c);
        MAIN.post(() -> {
            if (current == null || !track.key.equals(current.key)) art = null;
            current = track;
            if (starting) return;
            if (service != null && service.foreground) {
                service.publish();
            } else if (track.rate > 0) {
                try {
                    starting = true;
                    context.startForegroundService(new Intent(context, MoiMediaService.class));
                } catch (RuntimeException error) {
                    starting = false;
                    Log.w("moi", "Cannot start playback service", error);
                    command(STOP);
                }
            } else if (service != null) service.publish();
        });
        return 1;
    }

    @Override public void onCreate() {
        super.onCreate();
        service = this;
        NotificationChannel channel = new NotificationChannel(CHANNEL, "Media playback", NotificationManager.IMPORTANCE_LOW);
        channel.setSound(null, null);
        getSystemService(NotificationManager.class).createNotificationChannel(channel);
        wake = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, getPackageName() + ":playback");
        wake.setReferenceCounted(false);
        session = new MediaSession(this, "moi");
        session.setPlaybackToLocal(ATTRIBUTES);
        session.setSessionActivity(PendingIntent.getActivity(this, 0, new Intent(this, MoiActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_IMMUTABLE));
        session.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { command(PLAY); }
            @Override public void onPause() { command(PAUSE); }
            @Override public void onStop() { command(STOP); }
            @Override public void onSkipToPrevious() { command(PREVIOUS); }
            @Override public void onSkipToNext() { command(NEXT); }
            @Override public void onSeekTo(long ms) { command(SEEK + Math.min(Math.max(ms, 0), Long.MAX_VALUE - SEEK)); }
        }, MAIN);
        IntentFilter filter = new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(unplugged, filter, RECEIVER_NOT_EXPORTED);
        else registerReceiver(unplugged, filter);
    }

    private PendingIntent action(int code) {
        return PendingIntent.getService(this, code, new Intent(this, MoiMediaService.class)
            .putExtra("command", code), PendingIntent.FLAG_IMMUTABLE);
    }
    private final Runnable retire = () -> {
        if (current != null && current.rate == 0) {
            stopForeground(STOP_FOREGROUND_DETACH);
            foreground = false;
        }
    };
    private void publish() {
        Track t = current;
        if (t == null) { finishPlayback(); return; }
        boolean playing = t.rate > 0;
        session.setMetadata(new MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, t.title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, t.artist)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, t.album)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, t.duration)
            .putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, art).build());
        session.setPlaybackState(new PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE |
                PlaybackState.ACTION_STOP | PlaybackState.ACTION_SKIP_TO_PREVIOUS | PlaybackState.ACTION_SKIP_TO_NEXT |
                (t.duration > 0 ? PlaybackState.ACTION_SEEK_TO : 0))
            .setState(playing ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED, t.position, t.rate, t.time)
            .build());
        session.setActive(true);
        Notification notification = new Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.moi_playback).setLargeIcon(art).setContentTitle(t.title)
            .setContentText(t.artist).setCategory(Notification.CATEGORY_TRANSPORT)
            .setContentIntent(session.getController().getSessionActivity()).setDeleteIntent(action(STOP))
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(playing).setOnlyAlertOnce(true)
            .addAction(android.R.drawable.ic_media_previous, "Previous", action(PREVIOUS))
            .addAction(playing ? android.R.drawable.ic_media_pause : android.R.drawable.ic_media_play,
                playing ? "Pause" : "Play", action(playing ? PAUSE : PLAY))
            .addAction(android.R.drawable.ic_media_next, "Next", action(NEXT))
            .setStyle(new Notification.MediaStyle().setMediaSession(session.getSessionToken())
                .setShowActionsInCompactView(0, 1, 2)).build();
        MAIN.removeCallbacks(retire);
        if (!foreground && (playing || starting)) {
            startForeground(NOTICE, notification);
            foreground = true;
        } else getSystemService(NotificationManager.class).notify(NOTICE, notification);
        if (playing && !wake.isHeld()) wake.acquire();
        if (!playing) {
            if (wake.isHeld()) wake.release();
            if (foreground) MAIN.postDelayed(retire, 300000);
        }
    }

    @Override public int onStartCommand(Intent intent, int flags, int id) {
        int code = intent == null ? 0 : intent.getIntExtra("command", 0);
        if (current == null) finishPlayback();
        else if (code != 0) command(code);
        else publish();
        starting = false;
        return START_NOT_STICKY;
    }
    private void finishPlayback() {
        MAIN.removeCallbacks(retire);
        session.setActive(false);
        if (wake.isHeld()) wake.release();
        stopForeground(STOP_FOREGROUND_REMOVE);
        getSystemService(NotificationManager.class).cancel(NOTICE);
        foreground = false;
        stopSelf();
    }
    @Override public void onTaskRemoved(Intent intent) {
        command(STOP);
        finishPlayback();
    }
    @Override public void onDestroy() {
        MAIN.removeCallbacks(retire);
        unregisterReceiver(unplugged);
        if (wake.isHeld()) wake.release();
        session.release();
        service = null;
        super.onDestroy();
    }
    @Override public IBinder onBind(Intent intent) { return null; }
}
