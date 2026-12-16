# Native services

See the [platform matrix](capabilities.md) for backend coverage. Use `(system/supports? 'camera)` after importing `moi/system` to check if the app includes the camera adapter. Use the camera API to discover devices and open a stream. You can also [request permission separately](system.md#request-camera-access) before opening.

[System preferences and links](system.md) · [Files](#app-files) · [Documents and dialogs](documents.md) · [Windows and displays](windows.md) · [SQLite](#sqlite-databases) · [Typed records](#typed-records) · [Camera](#camera) · [Playback](#audio-and-video) · [Clipboard and controllers](#clipboard-and-controllers) · [Sensors and haptics](#sensors-power-and-haptics)

Import each service in the Scheme library or program that uses it. The code below runs inside a moi app. The [build system](projects.md#how-builds-work) uses imports to decide when to link SQLite and declare Android camera access.

## App files

```scheme
(import
  (chezscheme)
  (prefix (moi files) files/))
(define files (files/open-root "Notes"))
(unless (files/exists? files "drafts") (files/create-directory! files "drafts"))
(files/write-text! files "drafts/first.txt" "Hello, moi!")
(files/read-text files "drafts/first.txt")
(files/entries files "drafts")
```

`open-root` creates a data directory under the SDL preferences directory. Choose a stable name of 1–127 ASCII letters, digits, hyphens or underscores. Windows stores preferences under the user's roaming application data. Android uses the installed app's private files. Files survive app restarts. Clearing app data or uninstalling the Android app removes them.

Use UTF-8 strings with `read-text` and `write-text!`, or bytevectors with `read-bytes` and `write-bytes!`. Both writers close a new file beside the destination, then replace it with a single rename. A failed write keeps the previous file. This does not guarantee persistence through a power loss. `move!` also replaces an existing destination file.

Paths are relative to the root and use forward slashes. `resolve` returns the OS path for interoperability. Absolute paths, empty components, parent traversal, device names and existing symbolic links below the root are rejected. This interface is for trusted application data. It cannot protect against another process replacing paths during a file operation. Operations are synchronous. For very large files use Chez ports with `resolve`.

Use `entries` on a root or a named directory for a sorted list, and `exists?` and `directory?` to check paths. `create-directory!` creates one level. `remove-file!` deletes a regular file. `remove-directory!` requires an empty directory. I/O failures raise Scheme conditions.

Run `moi test --suite native-services --service files --target windows` or substitute `--target x86_64 --serial DEVICE_ID` for the emulator. Tests use an isolated application and cover failed replacements, Unicode, binary data and invalid paths.

## SQLite databases

The [SQLite amalgamation](https://www.sqlite.org/download.html) is pinned in the SDK. Run `./moi.cmd setup` when upgrading a source checkout. Normal builds link the engine only when they import `(moi database)`. Development builds include it for live imports.

```scheme
(import
  (chezscheme)
  (prefix (moi files) files/)
  (prefix (moi database) database/))
(define files (files/open-root "Notes"))
(define migrations
  (list
    (lambda (d) (database/execute! d "CREATE TABLE notes (id INTEGER PRIMARY KEY, title TEXT NOT NULL)"))
    (lambda (d) (database/execute! d "ALTER TABLE notes ADD COLUMN done INTEGER NOT NULL DEFAULT 0"))))
(database/with-database files "notes.db" migrations
  (lambda (d)
    (database/execute! d "INSERT INTO notes(title) VALUES (?)" "First note")
    (database/query d "SELECT id, title FROM notes WHERE done=? ORDER BY id" #f)))
```

Append one migration procedure per schema version. Opening runs the missing steps in a transaction and records progress in SQLite's `user_version`. An error rolls back the upgrade. Opening a newer database with older code raises a condition. Keep previously shipped migrations unchanged.

`with-database` closes the connection on return or error. For a long-lived connection use `open-database` with the same first three arguments, then `close!` on stop. Run `(database/transaction d thunk)` for a batch of writes. Nested calls use savepoints. An exception or nonlocal exit rolls back that scope. Let the library manage transaction boundaries.

Pass exactly one statement and bind values to `?` placeholders. `query` returns a list of row vectors. `execute!` returns SQLite's most recent change count for inserts, updates and deletes. `last-insert-id` returns the last inserted row ID. Parameters support signed 64-bit integers, finite numbers, booleans (0 or 1), UTF-8 strings, bytevectors and `database/sql-null`. Catch SQLite failures with `database-error?` and inspect `database-error-code`. The API is synchronous. Keep work on the app thread short.

Run the service tests with `--service database` for bound values, duplicate keys, savepoints, upgrade recovery and reopen checks.

### Typed records

Declare an immutable record and its table together. The first field is an integer or text primary key. Subsequent required fields can be `integer`, `text`, `real` (finite flonum), `blob` or `boolean`.

```scheme
(import
  (chezscheme)
  (prefix (moi files) files/)
  (prefix (moi database) database/))
(define files (files/open-root "Notes"))
(database/define-entity task "tasks" [id integer primary-key] [title text] [done boolean])
(define (create-tasks d) (database/create-table! d task-entity))
(database/with-database files "tasks.db" (list create-tasks)
  (lambda (d)
    (database/save! d task-entity (make-task 1 "Buy lemons" #f))
    (let ([row (database/find-by-id d task-entity 1)])
      (when row (display (task-title row))))
    (database/query-entities d task-entity "SELECT id, title, done FROM tasks WHERE done=?" #f)))
```

The example generates `make-task`, `task?`, field accessors and `task-entity`. Constructors check field types. `save!` inserts or updates by key. `find-by-id` returns the record or `#f`. `all` returns records ordered by key. `delete-by-id!` returns the affected row count. Select fields in declaration order when using `query-entities`. Use raw `query` for joins, nullable columns and aggregates. When changing a deployed entity, keep the old schema in the original migration and append an explicit upgrade.

## Audio and video

Run `moi add moi-playback` for a single local player and import `moi-playback:playback` in a `.moi` file or `(prefix (moi-playback) playback/)` in Scheme. For tags and artwork, run `moi add moi-metadata` and import `moi-metadata:metadata`. Either package works independently. See the [migration guide](libraries.md#migrating-media-projects).

Windows uses [MediaPlayer in frame server mode](https://learn.microsoft.com/en-us/uwp/api/windows.media.playback.mediaplayer.copyframetovideosurface). Android uses [MediaPlayer](https://developer.android.com/reference/android/media/MediaPlayer) and a TextureView. Linux requires an imported playback provider such as `moi-mpv`. [Install its dependencies](linux.md#media-playback) before building. Available codecs depend on the OS and provider. Use H.264 with AAC in an MP4 container for the sample video.

```scheme
(playback/load-asset! "intro.mp4")
;; In the update loop, wait for the first paused state before playing.
;; Import moi/layout for bounds in viewport units.
(playback/video! (layout/bounds 0 64 360 204))
```

- Call `(playback/choose!)` on the application thread. When it returns `#t`, poll `(playback/selection)` on a timer. It returns `#f` while the dialog is open, then a list of desktop paths or Android content URIs. An empty list means no files. The list is consumed once. Use `(playback/load-file! path)` with each selection. Android access may expire when the app exits.
- Call `(playback/choose-directory!)` and poll `(playback/directory-selection)` for `#f` while pending, an empty list on cancellation or a singleton list with the selected path. Use one picker at a time. Desktop pickers start in Music when available. `(playback/document-provider?)` reports whether selections use Android document grants. Android requests read access to a document tree and retains the grant. Check for a pending result at startup too, since Android can recreate the app while the picker is in front. Reading a result consumes it.
- On a worker, `(metadata/directory-entries path)` lists one level as `(directory? path display-name)` triples. Use the returned paths intact. Windows skips reparse points and Linux skips symlinks. An unreadable directory or listing over 4 MiB returns `#f`. Bound recursive scans and skip repeated paths. `(metadata/media-tags path)` returns `(title artist album seconds)` from the platform, with empty strings or zero for missing fields, or `#f` on failure.
- `(metadata/directory-entries path 'versioned)` adds a fourth field for incremental indexing. It is an opaque string derived from the last modification time and size available in the listing, or `#f` for directories and providers without either field. Compare it only for the same path. A file can change without changing this hint. `(playback/cover-rgba path side)` gives the packed RGBA8 bytes behind `cover-art` for caching, or `#f` if unavailable.
- Use `(metadata/display-name path)` in a worker to get the filename for a selection. Android may need to query the document provider and returns `#f` if no name is available. Keep the original selection for playback.
- Call `(metadata/cover-art path side)` on a worker to read artwork without interrupting playback. It returns a square [canvas bitmap](canvas.md) with a side of 1–1024 pixels, or `#f` if no usable image is available. The crop is centered. Windows requests an [image-only shell thumbnail](https://learn.microsoft.com/en-us/windows/win32/api/shobjidl_core/nf-shobjidl_core-ishellitemimagefactory-getimage) and falls back to the picture in an ID3v2.4 tag. Android reads [embedded artwork](https://developer.android.com/reference/android/media/MediaMetadataRetriever#getEmbeddedPicture()) or a representative video frame. Keep a small thumbnail for each row and request a larger image only for the current item.
- Both load calls replace the current item and prepare asynchronously. `(playback/status)` returns `empty`, `loading`, `paused`, `playing`, `ended` or `failed`. An accepted load can still fail, for example when a codec is unavailable. Call `(playback/play!)` once prepared. Pause on lifecycle suspension with `(playback/pause!)` and release resources with `(playback/close!)` on stop.
- `(playback/position)` and `(playback/duration)` use seconds. Use `(playback/seek! seconds)`, `(playback/volume! level)` from 0 to 1, and `(playback/speed! rate)` from 0.5 to 2. Position can lag an asynchronous seek. Android requests audio focus and pauses on loss.
- `(playback/fullscreen! #t)` requests a fullscreen window and landscape video on Android. Pass `#f` to return to the windowed layout and restore portrait mode on Android. Recalculate the display rectangle on resize.
- `(playback/video-size)` returns a layout box with zero width and height for audio. `playback/video!` preserves the aspect ratio. Reserve the entire rectangle for video. On Android it sits above the SDL surface and ignores canvas transformations, clipping and opacity. Use `(playback/hide-video!)` before covering the player with a sheet or changing screens. On Windows call `playback/video!` on each frame to composite the latest texture.

Use `(playback/brightness! level)` during fullscreen playback. Values between 0 and 1 control the video gain on Windows and Linux or the app window’s brightness on Android. Leaving fullscreen restores normal output.

### Optional movie codecs

Run `moi add moi-mpv` to install the [moi-mpv package](https://github.com/moi-meta/moi-mpv), then import `moi-mpv:mpv` alongside `moi-playback:playback` in your `.moi` file to decode selected files and packaged assets with libmpv. Windows and Android projects importing only `(moi-playback)` keep the platform player. The 3.0.0 plugin uses mpv 0.41.0 for all four targets. The first build downloads checksum-pinned [headers](https://github.com/mpv-player/mpv/tree/v0.41.0/include/mpv) and the [desktop](https://github.com/jason-yau/mpv-prebuilt/releases/tag/20260906162952) or [Android](https://github.com/yuroyami/libmpv-kotlin-multiplatform/releases/tag/v0.3.0) runtime into the SDK. Only projects importing this library ship the additional codecs. Review the [upstream licenses](https://github.com/mpv-player/mpv/blob/v0.41.0/Copyright) and the specific build and dependency licenses before distributing your application.

The player reads local selections through SDL streams and requests MediaCodec, Direct3D 11 or automatic Linux hardware decoding with a software fallback. A separate worker uses libmpv's software render API to composite subtitles and frames up to 1920 × 1080. The SDL renderer draws the last completed texture on every repaint, including during paused playback. This path still includes a CPU frame copy.

Once a local file is ready, `(mpv/audio-tracks)` and `(mpv/subtitle-tracks)` return lists of `(id . label)` pairs. Pass an ID to `mpv/select-audio!` or `mpv/select-subtitle!`, or pass `-1` to disable subtitles. `mpv/audio-track` and `mpv/subtitle-track` report the selected IDs. Selection and opening tracks are asynchronous. Requery after switching files. `(mpv/attach-subtitle! absolute-path)` adds and selects a local subtitle. Copy a document URI into private storage before attaching it.

Use `(mpv/pick! kind)` for `'playlist`, `'save` or `'subtitle`, then poll `playback/selection`. On a worker, `mpv/read-document` and `mpv/write-document!` transfer up to 4 MiB of bytes from or to the selected path. `mpv/movie-hash` returns the OpenSubtitles fingerprint of a seekable file at least 128 KiB long. `mpv/relative-document` resolves a sibling name. On Android use `mpv/retain-document!` for saved selections. For siblings, launch `mpv/choose-folder!` and poll `mpv/folder-result` for `"ready"`, `"cancel"` or `"denied"`. Resolution depends on the system document provider and the granted folder.

Use `(mpv/player-keys! #t)` to route SDL keyboard events to the active player. Disable routing on exit or before showing a modal. Poll `mpv/player-action` for `#f`, `sync` or a host command (`leave`, `controls`, `queue`, `open`, `next`, `previous`, `first`, `last`, `ontop`, `remember`, `quit`). Use `mpv/player-level`, `mpv/player-muted?`, `mpv/player-rate` and the playback position and status to synchronize controls. Use `mpv/set-player-muted!`, `mpv/toggle-on-top!` and `mpv/quit!` to change mute, toggle the desktop window's stacking order or post a quit event.

Run `moi test --suite native-services --service cinema` to test switching both silent audio streams and loading a SubRip sidecar alongside the embedded subtitle in the four-second MKV fixture.

## Camera

Import `(moi camera)` to include capture and preview in an application build.
The canvas library alone leaves out the camera driver. Its low-level
`camera-preview` returns `#f` when no camera module is linked.
Live development hosts include the bindings to support reloads. Android
still requires the camera import for the permission.

From the repository root, run [the camera sample](../examples/camera.moi) with `./moi.cmd run examples/camera.moi --target windows` or `./moi.cmd run examples/camera.moi --serial DEVICE_ID`. On Android this [standalone script](projects.md#single-file-experiments) shares the mascot demo’s package ID. Use a test device if you want to keep the mascot installed.

Tap **Open camera** to start a preview. **Save photo** writes the latest frame to the app's private `snapshot.png` and closes the stream.

In `.moi`, import `moi/camera`. In Scheme, import `(prefix (moi camera) camera/)` to use the service. On Android this import adds the optional camera feature and permission to the APK. Rebuild when adding or removing it. Android requests runtime permission on open. The user can deny it. On Windows the OS can also restrict camera access. The service uses [Camera2](https://developer.android.com/ndk/reference/group/camera) on Android to respect each color plane's stride, and [SDL camera capture](https://wiki.libsdl.org/SDL3/SDL_OpenCamera) on Windows.

1. Enumerate `(camera/devices)` and inspect `device-id`, `device-name` and `device-position` (`front`, `back` or `unknown`). An empty list means no devices were found.
2. After an explicit user action call `(camera/open! device)` or supply a preferred width and height in sensor coordinates. The default is 640 by 480. One stream can be open at a time. A second open returns `busy`.
3. Poll `(camera/status)` on a timer. Handle `pending`, `ready`, `denied`, `disconnected`, `unavailable` and `closed`. Call `(camera/update!)` when ready. It returns true when a new frame is available. Redraw only then.
4. Draw `(camera/preview bounds)` in a canvas painter. It respects the current transform, clip and opacity. Use `(camera/width)` and `(camera/height)` for the upright image dimensions. Both are zero until the first frame.
5. `(camera/png)` returns a bytevector. `(camera/save! root name)` uses the atomic file writer. Both require a frame. Call `(camera/close!)` when leaving the preview. The runtime also closes the stream on pause and exit. Reopen after resume when the user requests it.

Run `moi test --suite native-services --service camera` with a Windows target for a synthetic rotated surface, device absence and simulated disconnect. The Android test needs a dedicated moi emulator with at least one emulated camera. Start the Android emulator with `-camera-back emulated` or configure a virtual camera in the AVD. The test checks permission outcomes, overlapping requests, capture, saving, background release and reopening. On Android 11 it dismisses the permission dialogs. On Android 15 it sets a fixed denial for the disposable test app. The Windows test never opens a webcam.

## Clipboard and controllers

Import `moi/clipboard` to call `(clipboard/write-html! "<b>Ready</b>" "Ready")`. This publishes an HTML fragment and a plain-text fallback together. `(clipboard/read-html)` returns a string or `#f`. Treat pasted markup as untrusted. A plain-text clipboard, missing permissions or an unavailable display can prevent an HTML read. Android may restrict background access.

The clipboard is available to text fields in every build. Import `(moi gamepad)`
for controller discovery, polling and rumble. Regular builds omit the
controller bindings when no imported library uses them. SDL itself is shared.

```scheme
(import
  (chezscheme)
  (prefix (moi clipboard) clipboard/)
  (prefix (moi gamepad) gamepad/))
(define (copy-note title) (clipboard/write-text! title))
(define (jump? controller)
  (and (gamepad/connected? controller) (gamepad/pressed? controller 'south)))
```

Ask for clipboard data in response to a paste action. `clipboard/read-text` returns text or `#f` when unavailable. The OS may restrict access in the background. `clipboard/write-text!` and `clipboard/clear!` return a success flag. Clipboard text cannot contain a NUL character.

`gamepad/devices` lists controllers. Each has a `device-id` and `device-name`. Call `gamepad/open!` on a chosen device and check its result. Poll an open controller on a timer. `gamepad/pressed?` accepts face buttons `south`, `east`, `west`, `north`, directions `up`, `down`, `left`, `right`, and the [other SDL gamepad controls](../scheme/moi/gamepad.sls). `gamepad/axis` returns a normalized stick value between -1 and 1 for `left-x`, `left-y`, `right-x` or `right-y`. The two triggers, `left-trigger` and `right-trigger`, range from 0 to 1.

`(gamepad/rumble! controller 0.3 0.6 120)` sends low and high motor strengths and duration in milliseconds. It returns false for unsupported devices. Use `gamepad/close!` when done. A disconnect or pause also closes the controller. Check `gamepad/connected?` and enumerate again on resume. Closed inputs read as false or zero.

The `peripherals` test suite creates and disconnects a virtual SDL controller. It uses SDL's dummy video driver for an isolated clipboard on Windows. Use a disposable emulator for Android clipboard tests.

## Sensors, power and haptics

In `.moi`, import `moi/device`. In Scheme, import `(prefix (moi device) device/)`. `(device/battery)` returns a percentage or `#f`. `(device/accelerometer)` returns a three-axis vector in meters per second squared. `(device/gyroscope)` returns angular velocity in radians per second. Both sensors return `#f` on unavailable hardware and open on first use. Call `(device/close-sensor)` to release both. The event loop also closes them on pause and exit.

`(device/haptic)` requests a short Android tap response subject to system settings. It is a no-op on Windows. Use `(moi:haptic-effect)` from `(moi)` to schedule the same feedback as an effect.

## Verification

Run these commands from the repository root. Replace `files` with `database`, `camera` or `peripherals` for each corresponding probe. Replace `DEVICE_ID` with the serial of a disposable Android emulator with both cameras set to **emulated**. The [standard test profiles](testing.md#android-emulators) start with cameras disabled. The tests install and remove their own test packages. The camera test changes camera permission only for its disposable package. The clipboard test writes and clears text in the emulator.

```text
moi test --suite native-services --service files --target windows
moi test --suite native-services --service files --target x86_64 --serial DEVICE_ID
```

All four suites passed on Windows x64, Android 15 x86_64 and Android 15 ARM64 via the emulator's translation layer. The Android emulator used 16 KiB pages. The Windows camera and gamepad tests used synthetic input. The Android camera used emulated devices. Controller tests used SDL virtual hardware. The accelerometer, gyroscope and battery tests checked emulator readings. The haptic check exercises the callback only. Physical camera quality, controller rumble and vibration still need hardware to evaluate.

`tests/distribution.ss` checks the mascot demo for test-only native functions, development services, the optional SQLite engine and the Android camera permission. Use a directory containing the Windows demo ZIP and both Android APKs.
