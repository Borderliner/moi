# Android media controls

Call the session API from the app thread, including for updates triggered by worker results. Android callbacks enter a queue that the app thread drains.

Import `moi/media-session` in a player to publish its current track to Android. The import enables a private foreground service, a platform MediaSession and a MediaStyle notification. It adds the foreground service, media playback and wake lock permissions. The module has no decoder or queue of its own. Apps without the import ship none of this service code. On desktop these calls return `#f`. Use `(media-session/available?)` to decide whether to use the session path. Start your decoder directly when integration is absent. See [Sona](../examples/sona/) for a player using [separate playback and metadata packages](libraries.md).

```scheme
(import
  moi/media-session)

(defn start-song [song play-song]
  (and (media-session/acquire!)
       (if (play-song song)
           (media-session/publish! song.id song.title song.artist song.album
             song.duration 0 1)
           (begin (media-session/end!) #f))))
```

Pass a record with the five fields shown and a `play-song` procedure that returns true when the decoder starts. For asynchronous decoders, publish on the playback event and end the session on failure. Acquire audio focus immediately before starting playback from a visible app or existing session. A false result means playback should wait. Publish a stable track key, display strings, duration and position in seconds and playback speed. Only the display strings appear in system metadata. Pass 0 for speed when paused. Publish again on track changes, seeks, speed changes or pause. Android estimates progress between updates. Use `(media-session/artwork! side rgba)` after publishing a track to add a square RGBA8 image up to 1024 pixels wide.

The event loop delivers `(media command value)` to the same update function as the player UI. Handle `play`, `pause`, `next`, `previous`, `stop` and `seek`. Only seek carries a position in seconds. Other commands carry `#f`. Loss of audio focus and disconnecting a wired headset request a pause. Pause the decoder before calling `(media-session/end!)` for stop. End the session on playback failure, queue exhaustion and app exit. The app decides what to do for videos.

Home or screen lock suspends rendering and app timers. An active session still receives media commands and approximately four `(media tick #f)` messages per second. Use these to poll the decoder and advance the queue without drawing. You can also use `(media-session/background!)` to minimize the player from its root Back handler. Background updates run on the app thread. Leave navigation and rendering until resume.

[See Sona](../examples/sona/sona/app.moi) for a complete player. Playback remains tied to the running app. Removing the task or killing the process ends playback. There is no cold start from a headset or persistent queue restoration. Pausing releases the wake lock and audio focus. After five minutes paused the service gives up foreground priority. Android controls when to show, retain or dismiss the panel. This media notification is separate from ordinary app alerts.
