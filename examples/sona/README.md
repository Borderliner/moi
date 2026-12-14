# Sona

A local music and video player for Windows and Android, built with moi, Chez Scheme and SDL3. Sona opens with an empty library on both platforms. Choose **Open files** for a song or video, or **Playlists** for an existing music queue. The screenshots use the [test media](tests/media), which stays out of app builds.

![Sona on Windows with Afterglow ready to play and six tracks in the library](../../docs/sona-windows.png)

## Try it

Use the CLI from the same checkout as Sona. Run these commands from the repository root in PowerShell.

```powershell
./moi.ps1 run examples/sona --target windows
./moi.ps1 build examples/sona --target windows --release
./moi.ps1 build examples/sona --target arm64-v8a --release
```

Extract the entire Windows ZIP and run `Sona.exe`. Android release builds need [a signing key](../../docs/distribution.md#signing) for installation. For a development APK, omit `--release`.

<p align="center">
  <img src="../../docs/sona-music.png" width="235" alt="The spinning record, favorite and track waveform on Android">
  <img src="../../docs/sona-library.png" width="235" alt="The library sheet with the All filter selected on Android">
  <img src="../../docs/sona-video.png" width="235" alt="Orbit paused six seconds into the video on Android">
</p>

- **Playlists** opens an M3U or M3U8 file as a new music queue. Save exports the imported songs in library order. It excludes videos. On Windows, songs next to the playlist use relative paths. On Android, exported document URIs belong to the same device and depend on provider access. Grant the containing folder before loading a playlist with relative entries.
- Select **Open files** or the **+** button to play local media. On narrow screens the queue button slides the library up from below the player. Close or Back reverses the motion. A paused video keeps its frame behind the moving sheet. Reopen an item there to pause or resume it.
- Filter by **Music**, **Videos** or **Liked**. A single sliding pill marks the selection. Hover and keyboard focus change the label color. Next follows the filter when it includes the current item. Previous restarts a playing track after three seconds. Shuffle remembers the last 64 selections. Repeat cycles through off, all and one.
- Drag the waveform or seek bar to scrub. Tap the speed to cycle between 1×, 1.25×, 1.5×, 2× and 0.75×. Double-tap either half of a video to skip back or forward ten seconds. The expand button enters fullscreen. Tap once there to toggle controls. Swipe vertically or scroll on the left to change brightness, or on the right to adjust volume. Escape or Android Back returns to the player.
- The player remembers volume and favorite IDs in local app storage. An ID can be a path or a document URI. Selected files stay in place and the imported queue lasts for the session. Reopen a file to see its favorite again. Playback pauses when the app is suspended.

## Fullscreen keyboard controls

Sona passes keyboard input to [mpv’s built-in bindings](https://mpv.io/manual/stable/#keyboard-control) while a fullscreen video has focus. Opening a dialog or leaving fullscreen releases held keys. This keeps shortcuts out of the library, file picker and dialogs.

| Keys | Action |
| --- | --- |
| ← / → | Seek backward or forward about 5 seconds, depending on keyframes |
| ↓ / ↑ | Seek backward or forward about a minute |
| Shift + ← / → or Shift + ↓ / ↑ | Seek exactly 1 or 5 seconds |
| Space or P, `,` / `.` | Toggle playback or step backward / forward one frame |
| `[` / `]`, Backspace | Change speed or restore normal speed |
| M, 9 / 0 | Toggle mute or adjust volume |
| J, Shift + J, V, `#` | Cycle subtitles forward or backward, toggle visibility, or cycle audio |
| I, O | Display playback statistics or progress |
| F or Escape | Return to the player |

Sona handles the window and queue. **Delete** toggles the controls, **F8** opens the library, **<** and **>** change tracks, **Enter** advances, and **Shift + Home / End** selects the first or last item. **Ctrl + V** opens the local picker. **Q** quits and **Shift + Q** saves the current video's position for the next time you open it. Sona uses a single saved position. Standalone mpv configuration and external scripts are disabled.

## Audio and subtitles

Open a local video and select **CC** beside the fullscreen button. The highlighted rows show the active audio and subtitle tracks. Select another track, **Subtitles off** or **Open subtitle file**. In fullscreen, tap once to reveal the controls.

For automatic local subtitles, put `Film.srt` next to `Film.mkv`. Sona also checks `.ass`, `.ssa`, `.vtt` and `.sub`. Android grants access to individual files by default. Choose **CC → Allow folder access** and select the containing folder through the same document provider to let Sona find neighboring files.

### OpenSubtitles

1. Copy your [OpenSubtitles API key](https://opensubtitles.stoplight.io/docs/opensubtitles-api/e3750fd63a100-getting-started). In **CC → OpenSubtitles**, choose **Paste API key from clipboard**. The key stays in the app’s local data directory on that device. **Remove API key** deletes the local copy.
2. **Auto-download** cycles through English, Persian and Off. English is the default once a key is configured. If no local or embedded subtitles exist, Sona checks its cache, then sends a movie fingerprint and language to OpenSubtitles. It only downloads an exact fingerprint match automatically.
3. For other releases or languages, choose **Search in English** or **Search in Persian**. This sends the cleaned title and, when available, the fingerprint. Exact matches appear first. Tap a release to download and use its subtitle. Check the timing when choosing a different release.

Downloads use the account’s quota. Sona stores downloaded subtitles locally and leaves the original video directory untouched.

## How it works

Start at [main.moi](main.moi). The [model](sona/model.moi) uses `defstruct` for tracks and `defmodel` for the queue and playback state. Follow `defevent` handlers in [app.moi](sona/app.moi) and `defview` components in [view.moi](sona/view.moi) to see how [the application language](../../docs/language.md) connects input to the screen.

The [application](sona/app.moi) controls [native playback](../../docs/services.md#audio-and-video) and resolves Android document names on a worker. Sona requests SDL_GPU on Windows and Android, with the [standard renderer fallback](../../docs/renderer.md) if unavailable. Sona uses libmpv for media, including MKV with DTS audio. The build downloads the optional cinema dependencies on first use. Sona uses the filename and requests the file’s cover or video thumbnail in the background. The library stores small thumbnails. Only the current item needs a large sleeve and a reduced image for the glass backdrop. A music or video symbol identifies files without usable artwork.

The update uses [`extend-effects`](../../docs/runtime.md#composing-updates) to preserve commands from playback and file selection while scheduling dialog and keyboard timers. [`perform-when`](../../docs/async.md#conditional-work) replaces the cover request on a track switch and cancels it when no artwork is needed. Dismissing the playlist dialog cancels any pending import.

The [sheet and popup transitions](sona/sheet.moi) use [`ui/slide`](../../docs/motion.md#sliding-a-panel). Gesture handlers use `defevent` for named coordinates and deltas. The player chooses which side controls volume and how far a double tap seeks.

The [view](sona/view.moi) sizes the player from the safe area. The [moi-icons](https://github.com/Borderliner/moi-icons) package supplies tintable SVG masks. The [Sona logo](assets/icons/logo.svg) stays local. The [transport](sona/transport.moi) draws frosted glass over the cover backdrop and gives the title its own clipping region. Only overflowing titles request animation frames through [`ui/marquee`](../../docs/motion.md#scrolling-a-title). Reduced motion replaces scrolling with an ellipsis. With transparency disabled the controls use a solid surface.

The Windows accessibility test builds a separate project with four original instrumentals and two animated clips. Artist names are fictional. The test waveforms are sampled from the tracks. The first two covers use generated illustrations. The other artwork uses procedural graphics and frames from the clips. [Outfit](assets/fonts/outfit-OFL.txt) is bundled under the SIL Open Font License.

## Checks

```powershell
./moi.ps1 test examples/sona
./tests/access.ps1 -Sona -Background
./tests/native-services.ps1 -Suite playback
./tests/native-services.ps1 -Suite cinema
```

For a visual check, open a file with a title wider than the panel. Pause playback and check that the title still scrolls to the end and back without touching the heart. Switch to a shorter title and verify that it stays still.
