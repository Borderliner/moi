# Sona

A local music and video player for Windows, Linux, macOS and Android, built with moi, Chez Scheme and SDL3. Use **Choose folder** to index a collection or **Open files** for immediate playback. The screenshots are wide and compact Windows previews with the [test media](tests/media), which stays out of app builds.

![Sona’s draggable title bar above Afterglow and the pinned library](../../docs/sona-windows.png)

## Open media from another app

Sona 0.9.4 declares its [audio and video formats](moi.json) through the SDK's [file handling](../../docs/projects.md#open-files-from-the-operating-system). To add it to **Open with**, first unpack the release into a permanent location. Run `.\Sona.exe --register` on Windows or `./Sona --register` on Linux. Choose Sona as the default in Windows Settings or your desktop's file properties. Use `--unregister` before moving the folder. On macOS, install Sona.app and choose it in Finder. On Android, select Sona when opening a supported content URI from a file manager. The default choice stays with you.

Opening a file starts it at the front of the queue. Dropping files onto the window appends them. Sona requests an awake display during foreground video playback and releases it on pause, exit or a switch to music.

## Playback

Shuffle visits each queued track once. Repeat Off stops at the end, Repeat All starts a new pass, and Repeat One stays on the current track. Previous retraces recent selections.

Sona publishes audio to [Android's system media controls](../../docs/media-session.md). Start a song, press Home or lock the screen, then use the system panel or headset to pause, resume, seek or change tracks. The same queue, repeat and shuffle settings apply. Android receives the current title, artist, album and available artwork. Video pauses when Sona leaves the foreground. Back closes a sheet or dialog first and minimizes an active music player from the root screen. Removing the task ends playback. Sona does not restore a killed player from the lock screen.

The dialog and its controls fade in together over 200 ms and fade out over 150 ms. The menu resizes as you switch between subtitles and OpenSubtitles. Reduced motion skips these transitions.

Tap or click outside a Sona menu to close it. The panel header and padding stay inside the menu. In code, pass `#f` as the third argument to `dialog-layer` to require an explicit close action.

On desktop, drag the Sona logo, track name or empty space in the [title bar](../../docs/windows.md#drawing-a-desktop-title-bar) to move the window. Windows and Linux have a group of minimize, maximize or restore, and close buttons on the right. macOS keeps its native controls on the left. The track name yields space to the buttons in compact windows. Fullscreen video hides the entire header. If custom dragging is unavailable, the system title bar stays in place.

Drop music or video files onto Sona to append them to the queue in drop order. The current song keeps playing.

Sona uses [moi/documents](../../docs/documents.md) for all file and folder dialogs, playlist I/O and Android grants. The always-on-top shortcut uses [moi/window](../../docs/windows.md). The player imports [moi-playback](https://github.com/moi-meta/moi-playback) for transport and video, [moi-metadata](https://github.com/moi-meta/moi-metadata) for the library and cover art, and [moi-mpv](https://github.com/moi-meta/moi-mpv) for decoding. The app owns the queue, playlists, subtitle selection and shortcuts.

## Release comparison

These measurements document the 0.6.0 to 0.6.1 package split. For the current app version and dependency pins, see [moi.json](moi.json).

The same Windows x64 and Android ARM64 release commands built both versions. The APKs were unsigned. Both versions use libmpv 0.41.0 and exclude test media.

| Artifact | 0.6.0 with the SDK module | 0.6.1 with separate packages | Change |
| --- | ---: | ---: | ---: |
| Windows ZIP | 26,440,798 bytes | 26,443,295 bytes | +2,497 bytes |
| Android APK | 37,104,684 bytes | 37,123,100 bytes | +18,416 bytes |

Both release workloads completed with the 432-track fixture on Windows and the Android x86_64 emulator. The smaller dependency set benefits apps that only need tags and artwork. Sona uses both packages.

## Try it

On [macOS](../../docs/macos.md) run `./moi build examples/sona --target macos --release`. Extract the ZIP and open `Sona.app`. Keep its bundled libraries inside the app.

On Linux x64 install the [desktop](../../docs/linux.md#build-a-first-app), [network](../../docs/linux.md#http-and-websockets) and [playback](../../docs/linux.md#media-playback) dependencies. Run `./moi build examples/sona --target linux --release` and extract the archive under `build/release/org.moi.sona/`. Keep the `lib/` directory beside `Sona`. The app loads its bundled mpv engine when a file opens.

Run the Windows commands below from the repository root. The [manifest](moi.json) pins `moi-mpv` and the [player](sona/app.moi) imports it as `moi-mpv:mpv`. The desktop and Android releases omit the test media.

```powershell
.\moi.cmd run examples/sona --target windows
.\moi.cmd build examples/sona --target windows --release
.\moi.cmd build examples/sona --target arm64-v8a --release
```

Extract the entire Windows ZIP and run `Sona.exe`. Android release builds need [a signing key](../../docs/distribution.md#signing) for installation. For a development APK, omit `--release`.

<p align="center">
  <img src="../../docs/sona-music.png" width="235" alt="Light theme with album art and playback controls">
  <img src="../../docs/sona-library.png" width="235" alt="Pinned Library and mini player in a compact window">
  <img src="../../docs/sona-queue.png" width="235" alt="Dark theme showing the editable queue">
</p>

## Library and queue

- **Library** opens from the folder button. Choose a folder once to index it and its subfolders. Sona builds the index once for folders saved by older versions too. Subsequent launches read tags and thumbnails from the app’s private SQLite database without opening the media folder. Before choosing a folder, Library shows files opened during this session.
- Tap the circular arrows beside **Queue all** or choose **Library folder → Rescan library** after changing the folder’s contents. A rescan lists files, reuses unchanged entries, and reads tags and thumbnails only for new or changed files. Sona compares paths, names, size and modification time where available. If an Android provider omits these hints, an in-place edit may require forgetting and choosing the folder again. A complete scan removes missing tracks from Library. Cancelling or losing folder access preserves the previous index. Forgetting the folder clears the index and keeps the playback queue and OS document grant.
- Search titles, artists and albums. Select an artist or album to explore its tracks, use the heart for favorites, or switch to Videos. Sona uses system metadata with filename and artist/album folder fallbacks. Scans skip unreadable subfolders, stop at 10,000 media files and limit thumbnails to the first 48. Playback requests full artwork independently.
- Tap a track to play it now. A new track goes immediately after the current one. **+** appends a song, artist or album without interrupting playback. **Queue all** adds the visible results. An empty queue cues the first addition paused. Each path appears once. A checkmark means the item is already queued. Tap it or the three dots for more actions.
- **Queue** shows playback order. Add files, move or remove individual tracks, sort, keep only the current track, or jump back to an indexed artist or album. Play next and sorting turn shuffle off. Removing a playing track advances to the following one. Removing the last track stops playback. Queue edits never delete files or remove them from Library.
- **Queue → Playlists** opens an M3U or M3U8 file as a replacement music queue. Save exports local songs in queue order, excluding videos. Windows and Linux use relative paths for songs beside the playlist. Android document URIs depend on provider access. Grant the containing folder before loading relative entries.
- Both tabs share a panel that slides in from the right on desktop and up from the bottom on phones. Pin it to browse alongside the player, or close it for the full player area. A paused video keeps its frame behind the moving sheet. Fullscreen hides even a pinned panel.
- On compact Android screens Sona prepares the first visible controls over several frames after launch. This uses the rows already mounted by the lazy list and does no extra folder scan. When the sheet stops moving, Sona reuses the glass background as the rows scroll. See the [release measurements](../../docs/performance.md#sona-052-on-the-galaxy-a34).
- Next follows the queue even when the library is filtered. Previous restarts a playing track after three seconds. Shuffle remembers the last 64 selections. Repeat cycles through off, all and one.
- Drag the waveform or seek bar to preview a time while playback continues. Releasing sends one seek to the player. Taps and keyboard seeks still act immediately. Tap the speed to cycle between 1×, 1.25×, 1.5×, 2× and 0.75×. Double-click or double-tap the middle third of a video to enter or exit fullscreen. Use the left or right third to skip back or forward ten seconds. A single tap toggles the fullscreen toolbar immediately. It hides after 1.8 seconds of playback. Swipe vertically or scroll on the left to change brightness, or on the right to adjust volume. Escape or Android Back returns to the player.
- The sun and moon button switches between dark and light glass. Sona blurs each cover once in the background and fits the result to the window without stretching the artwork. Fullscreen video keeps dark controls in both themes. The player remembers the theme, panel pin, folder, volume and favorite IDs in local app storage. An ID can be a path or a document URI. Selected files stay in place and the imported queue lasts for the session. Reopen a file to see its favorite again. Playback pauses when the app is suspended.

## Video playback

Windowed video follows the source aspect ratio inside a two-unit border. The renderer clips the video and subtitles to the rounded inner edge. On wide screens, playback controls share a shallow bar below the picture. The fullscreen view uses the full display without a frame.

![Orbit paused in the wide player with the library closed](../../docs/sona-video.png)

### Video keyboard controls

Press **F** on a playing or paused video to enter fullscreen. Press **F** again or **Escape** to leave. Search fields, dialogs and file pickers keep their normal keyboard input.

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

In fullscreen, tap the video once to show the toolbar. Select the **speaker** beside **CC** to switch embedded audio tracks. The current track is highlighted. Use **CC** to choose subtitles, turn them off or load a file. In windowed mode, **CC** opens the combined audio and subtitle menu.

For automatic local subtitles, put `Film.srt` next to `Film.mkv`. Sona also checks `.ass`, `.ssa`, `.vtt` and `.sub`. Android grants access to individual files by default. Choose **CC → Allow folder access** and select the containing folder through the same document provider to let Sona find neighboring files.

### OpenSubtitles

1. Copy your [OpenSubtitles API key](https://opensubtitles.stoplight.io/docs/opensubtitles-api/e3750fd63a100-getting-started). In **CC → OpenSubtitles**, choose **Paste API key from clipboard**. The key stays in the app’s local data directory on that device. **Remove API key** deletes the local copy.
2. **Auto-download** cycles through English, Persian and Off. English is the default once a key is configured. If no local or embedded subtitles exist, Sona checks its cache, then sends a movie fingerprint and language to OpenSubtitles. It only downloads an exact fingerprint match automatically.
3. For other releases or languages, choose **Search in English** or **Search in Persian**. This sends the cleaned title and, when available, the fingerprint. Exact matches appear first. Tap a release to download and use its subtitle. Check the timing when choosing a different release.

Downloads use the account’s quota. Sona stores downloaded subtitles locally and leaves the original video directory untouched.

## How it works

Start at [main.moi](main.moi). The [model](sona/model.moi) uses `defstruct` for tracks and the queue and playback state. Follow `defevent` handlers in [app.moi](sona/app.moi) and `defview` components in [view.moi](sona/view.moi) to see how [the application language](../../docs/language.md) connects input to the screen.

The [application](sona/app.moi) controls [native playback](../../docs/services.md#audio-and-video) and resolves Android document names on a worker. Sona requests SDL_GPU on Windows, Linux and Android, with the [standard renderer fallback](../../docs/renderer.md) if unavailable. Sona pins the [moi-mpv 3.2.0 playback provider](https://github.com/moi-meta/moi-mpv/tree/v3.2.0) for media, including MKV with DTS audio. The first build fetches the provider and its verified libmpv runtime for the selected target. Sona uses the filename and requests the file’s cover or video thumbnail in the background. The library stores small thumbnails. Only the current item needs a large sleeve and a reduced image for the glass backdrop. A music or video symbol identifies files without usable artwork.

The update uses [`extend-effects`](../../docs/runtime.md#composing-updates) to preserve commands from playback and file selection while scheduling dialog and keyboard timers. [`perform-when`](../../docs/async.md#conditional-work) replaces the cover request on a track switch and cancels it when no artwork is needed. Dismissing the playlist dialog cancels any pending import.

The [library sheet](sona/sheet.moi) uses `view/slide` to preserve scroll position. [Dialogs](sona/view.moi) use the SDK modal layer to trap focus through the exit animation and restore it to the player. Gesture handlers use `defevent` for named coordinates and deltas. The player chooses which side controls volume and how far a double tap seeks.

The [Library and Queue](sona/collection.moi) share a sliding surface. Each tab owns its toolbar and lazy column. The panel reuses its row descriptions between playback ticks, while the current track’s bars read the playhead at paint time. The [release workload](../../docs/performance.md#reproduce-the-comparison) exercises both tabs with 432 tracks and checks their positions during interrupted slides.

The [view](sona/view.moi) sizes the player from the safe area. The [moi-icons](https://github.com/moi-meta/moi-icons) package supplies tintable SVG masks. The [Sona logo](assets/icons/logo.svg) stays local. The [transport](sona/transport.moi) draws frosted glass over the cover backdrop and gives the title its own clipping region. Only overflowing titles request animation frames through [`view/marquee`](../../docs/motion.md#scrolling-a-title). Reduced motion replaces scrolling with an ellipsis. With transparency disabled the controls use a solid surface.

The Windows accessibility test builds a separate project with four original instrumentals and two animated clips. Artist names are fictional. The test waveforms are sampled from the tracks. The first two covers use generated illustrations. The other artwork uses procedural graphics and frames from the clips. [Outfit](assets/fonts/outfit-OFL.txt) is bundled under the SIL Open Font License.

## Checks

```powershell
.\moi.cmd test examples/sona
moi test --suite access --app sona --background
moi test --suite native-services --service metadata
moi test --suite native-services --service playback
moi test --suite native-services --service cinema
```

For a visual check, open a file with a title wider than the panel. Pause playback and check that the title still scrolls to the end and back without touching the heart. Switch to a shorter title and verify that it stays still.

To check Android recovery on a disposable emulator, open **Choose folder** with no saved library. While the system picker is in front, run `adb -e shell am kill org.moi.sona` and check that `adb -e shell pidof org.moi.sona` returns no process. Pick a folder with media in a subfolder and allow access. The restarted player should open Library and list those files without asking again.

Open **Library folder** after the scan. Verify that the dialog shows the selected folder name on Android and the full path on Windows.
