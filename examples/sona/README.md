# Sona

A local music and video player for Windows and Android, built with moi, Chez Scheme and SDL3. Start with **Afterglow**, then choose **Orbit** in the library to switch from a record sleeve to video. The controls and queue stay in place.

![Sona on Windows with Afterglow ready to play and six tracks in the library](../../docs/sona-windows.png)

## Try it

Use the scripts in a checkout of the main branch. The playback library was added after moi 0.20.0. Run these commands from the repository root in PowerShell.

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

- **Playlists** opens an M3U or M3U8 file as a new music queue. Save exports the imported songs in library order. It excludes demo tracks and videos. On Windows, songs next to the playlist use relative paths. On Android, exported document URIs belong to the same device and depend on provider access. Grant the containing folder before loading a playlist with relative entries.
- Select **Open files** or the **+** button to play local media. On narrow screens the queue button slides the library up from below the player. Close or Back reverses the motion. Reopen an item there to pause or resume it.
- Filter by **Music**, **Videos** or **Liked**. A single sliding pill marks the selection. Hover and keyboard focus change the label color. Next follows the filter when it includes the current item. Previous restarts a playing track after three seconds. Shuffle remembers the last 64 selections. Repeat cycles through off, all and one.
- Drag the waveform or seek bar to scrub. Tap the speed to cycle between 1×, 1.25×, 1.5×, 2× and 0.75×. Double-tap either half of a video to skip back or forward ten seconds. The expand button enters fullscreen. Tap once there to toggle controls. Swipe vertically or scroll on the left to change brightness, or on the right to adjust volume. Escape or Android Back returns to the player.
- The player remembers volume and favorite IDs in local app storage. An ID can be a path or a document URI. Selected files stay in place and the imported queue lasts for the session. Reopen a file to see its favorite again. Playback pauses when the app is suspended.

## How it works

The [model](sona/model.sls) manages the queue and playback modes. The [entry point](main.ss) controls [native playback](../../docs/services.md#audio-and-video) and resolves Android document names on a worker. Format support depends on installed system codecs. Sona uses the filename and requests the file’s cover or video thumbnail in the background. The library stores small thumbnails. Only the current item needs a large sleeve and a reduced image for the glass backdrop. A music or video symbol identifies files without usable artwork.

The [view](sona/view.sls) sizes the player from the safe area. The [icons](assets/icons) are antialiased SVG masks tinted at draw time. The [transport](sona/transport.sls) draws frosted glass over the cover backdrop and gives the title its own clipping region. Only overflowing titles request [animation frames](../../docs/motion.md#continuous-motion-in-a-custom-painter). Reduced motion replaces scrolling with an ellipsis. With transparency disabled the controls use a solid surface.

The Android release starts with an empty library. The Windows build and Android development builds include four original instrumentals and two animated clips. Artist names are fictional. The bundled audio waveforms are sampled from the tracks. The first two covers use generated illustrations. The other artwork uses procedural graphics and frames from the clips. [Outfit](assets/fonts/outfit-OFL.txt) is bundled under the SIL Open Font License.

## Checks

```powershell
./moi.ps1 test examples/sona
./tests/access.ps1 -Sona -Background
./tests/native-services.ps1 -Suite playback
```

For a visual check, open a file with a title wider than the panel. Pause playback and check that the title still scrolls to the end and back without touching the heart. Switch to a shorter title and verify that it stays still.
