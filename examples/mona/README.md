# Mona

Mona is a music and video player built with [moi’s opt-in Scheme syntax](../../docs/syntax.md). It implements [Sona](../sona) as a separate project. Install both to compare them. Mona uses `org.moi.mona` on Android and its own `Mona` data directory on Windows. The two apps share a visual design and icon. They keep separate favorites, volume, playback position and subtitle settings.

## Run it

From the repository root in PowerShell, run the following commands.

```powershell
./moi.ps1 test examples/mona
./moi.ps1 run examples/mona --target windows
./moi.ps1 build examples/mona --target windows --release
./moi.ps1 build examples/mona --target arm64-v8a --release
```

Extract the entire Windows ZIP, then start `Mona.exe`. Android release builds require [signing](../../docs/distribution.md#signing). The project requests SDL_GPU and imports the optional [libmpv backend](../../docs/services.md#optional-movie-codecs). The first build prepares the playback dependencies.

Both builds start with an empty library. Select **Open files** for local music or video. **Playlists** loads M3U and M3U8 files and saves the music in your queue. For relative paths on Android, allow access to the parent folder. Open **CC** for audio, subtitles and optional OpenSubtitles setup. Mona does not import Sona’s key. The same [fullscreen shortcuts](../sona#fullscreen-keyboard-controls) and [subtitle options](../sona#audio-and-subtitles) apply to both players.

## Compare the implementations

| Feature | Sona | Mona |
| --- | --- | --- |
| Track and queue | [Records and accessors](../sona/sona/model.sls) | [`defstruct`, `defmodel` and named fields](mona/model.sls) |
| Playback commands | [Message dispatch](../sona/sona/app.sls) | [`defevent` with named payloads](mona/app.sls) |
| Library and controls | [Element builders](../sona/sona/collection.sls) | [`defview` and `bind`](mona/collection.sls) |
| Subtitle ranking | [Nested calls](../sona/sona/matches.sls) | [`->>` and list patterns](mona/matches.sls) |

Sona finds the selected item by reading the queue inside a predicate.

```scheme
(define (current d)
  (find (lambda (item) (equal? (source item) (deck-id d))) (deck-items d)))
```

Mona binds the fields as arguments. The procedure still accepts one deck and returns the selected track or `#f`.

```scheme
(defn current "Find the selected track in the full queue." [(fields deck items id)]
  (find (fn [(fields Track source)] (equal? source id)) items))
```

In a development REPL, try `(import (moi syntax) (mona model))` followed by `(doc current)`. For navigation, `(sequence-step d 1)` models a manual skip and `(sequence-step d 1 #t)` handles the end of playback. Both arities use the same queue rules.

## Check parity

`./moi.ps1 test` runs [a shared comparison](../../tests/players.ss) of both models. On Windows, `./tests/access.ps1 -Mona -Background` exercises the player through accessibility controls. That test stages [Sona’s test media](../sona/tests/media) in a temporary project. The app builds contain only the UI assets, including [Outfit](assets/fonts/outfit-OFL.txt), and the runtime.
