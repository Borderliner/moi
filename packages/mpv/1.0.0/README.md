# mpv

Use libmpv for local playback in a moi application. Requires moi 0.23.0 or later in the 0.x series. Supports Windows x64, Android arm64-v8a and Android x86_64.

```sh
moi add mpv@1.0.0
```

```scheme
(import (prefix (moi playback) player:) (prefix (mpv) v:))
```

Importing this plugin selects the player for the entire app. Continue to load and display files using the platform playback API. Use `(v:audio-tracks)` and `(v:subtitle-tracks)` for tracks. See the Sona example and the SDK services guide for document access, shortcuts and selection. Check the upstream binary licenses before distributing your app.
