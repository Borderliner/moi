# <img src="assets/moi.svg" alt="" width="44" height="44" align="center"> moi

The [pixel robot](examples/hello.ss) is the moi mascot. Download the [SVG logo](assets/moi.svg), [PNG logo](assets/moi.png) or [Windows icon](assets/moi.ico).

[Release notes for 0.11.1](CHANGELOG.md)

Write a reactive graphical app in Chez Scheme and run the same source on Android or Windows x64. moi handles the SDL3 window, input, rendering and application lifecycle.

## Installation

Run one command to install the latest stable moi SDK and the `moi` command. The installer prepares Chez Scheme for both Android targets and sets up SDL3, SQLite, the JDK, Gradle and the Android build tools. Allow several GB of disk space. The first run builds the compiler and can take several minutes.

**Windows x64 · Windows PowerShell 5.1 or PowerShell 7**

Install Visual Studio 2022 with **Desktop development with C++** and the Windows SDK first. Run this in a regular PowerShell window.

```powershell
irm https://raw.githubusercontent.com/Borderliner/moi/main/install.ps1 | iex
```

**Linux x64 and macOS · Bash or Zsh**

Use a glibc-based Linux distribution with a C compiler, Make, curl, tar, unzip and ICU, or install the Xcode Command Line Tools on macOS. Apple silicon may need Rosetta for the Android tools. Linux and macOS build Android apps. Windows also builds Windows desktop apps.

```bash
curl -fsSL https://raw.githubusercontent.com/Borderliner/moi/main/install.sh | bash && . "$HOME/.moi/env"
```

**Linux x64 and macOS · Fish**

```fish
curl -fsSL https://raw.githubusercontent.com/Borderliner/moi/main/install.sh | bash && source "$HOME/.moi/env.fish"
```

The [Bash](install.sh) and [PowerShell](install.ps1) scripts verify the release archive and pinned dependencies and install a private copy of PowerShell 7 if needed. The SDK lives in `$HOME/.moi/sdk`. Set `MOI_SDK` before installing to reuse an existing SDK directory. The launcher always goes in `$HOME/.moi/bin`.

These commands activate `moi` immediately. Windows saves the launcher directory in your user PATH. On Unix, the installer adds guarded startup lines for Bash, Zsh, Fish and PowerShell. Rerun the same command to upgrade.

**Create your first app**

```sh
moi new Counter
moi test Counter
moi build Counter
```

The default build creates an ARM64 Android APK and prints its path. On Windows, run `moi run Counter -Target windows` to open a desktop window. The examples below use `./moi.ps1` from a source checkout. With the installed SDK, use `moi` and pass the path to your project.

## Daybreak

[Daybreak](examples/daybreak) is a daily planner built with moi. Tap **Today** to browse the calendar, add a task or switch from sunrise to a starry sky. Tasks stay on the device.

<p>
  <img src="docs/daybreak.png" width="300" alt="Daybreak in daylight with a mountain sunrise, a balloon and five tasks">
  <img src="docs/daybreak-night.png" width="300" alt="The same task list under a starry sky in Daybreak’s night theme">
</p>

Try Daybreak on [Windows x64](https://github.com/Borderliner/moi/releases/download/v0.7.0/Daybreak-windows-x64-release.zip) or [Android ARM64](https://github.com/Borderliner/moi/releases/download/v0.7.0/Daybreak-arm64-v8a-release.apk). Extract the entire Windows ZIP before running `Daybreak.exe`. The Android demo uses a development signing key.

Run `./moi.ps1 run examples/daybreak -Target windows` or build the Android app with `./moi.ps1 build examples/daybreak -Target arm64-v8a`. Explore the [planner model](examples/daybreak/day/model.sls), [animated view](examples/daybreak/day/view.sls) and [keyed task list](examples/daybreak/day/agenda.sls). These screenshots and the demo below use the Windows renderer at 200% display scale.

## Design system

Try SDL GPU with `moi run Counter -Target windows -Renderer gpu`. The [renderer comparison](docs/renderer.md) explains why it remains opt-in. See the [canvas guide](docs/canvas.md#image-filters) for image filters and fallback behavior.

The [mascot demo](examples/hello.ss) counts taps, asks Android for haptic feedback and plots the accelerometer's three axes. Tap the robot to make it hop or drag and release it to see the spring. The battery indicator and motion view handle unavailable hardware. Tap the theme button above the robot to cycle through Night, Day and High Contrast.

Download the [Windows and Android demos](https://github.com/Borderliner/moi/releases/latest). For a new Android install, use `moi-arm64-v8a.apk` on an ARM64 phone or `moi-x86_64.apk` on an x86-64 emulator. To update a GitHub demo originally installed from 0.1.1 through 0.7.0, use the matching `moi-legacy-*.apk`. Both variants run the same demo. Android requires the signing key to match the installed copy.

<p>
  <img src="docs/greeting.png" width="240" alt="The Hello tab with a pixel mascot, Scheme greeting and tap counter">
  <img src="docs/day.png" width="240" alt="The same greeting in the Day theme with a focused theme switch">
  <img src="docs/high-contrast.png" width="240" alt="The High Contrast theme with a bright yellow focus outline">
</p>

The [theme guide](docs/themes.md) shows how to derive a palette, choose a font, set spacing and corner radii, and share motion curves across a view. Run `./moi.ps1 run examples/themes.ss -Target windows` to try the [interactive Theme studio](examples/themes.ss). Changes preserve the text you enter. The same Scheme source builds for Android.

## A declarative counter in Scheme

```scheme
(import (chezscheme) (prefix (moi state) moi:) (prefix (moi ui) ui:))

(define (update count event)
  (moi:event-case event
    [(increment) (+ count 1)]
    [else count]))

(ui:define-component (view count)
  (ui:inset 'page 20
    (ui:column 'counter 12 'center
      (ui:spacer 'top)
      (ui:label 'value (format "Count  ~a" count))
      (ui:button 'add "Add one" '(increment))
      (ui:spacer 'bottom))))

(ui:run 0 update view)
```

The view returns a tree of keyed elements. Mouse, touch, keyboard and accessibility activation can all send the same message to `update`. The [UI guide](docs/ui.md) covers controls, focus, gestures, painting and headless tests. Use [motion](docs/motion.md) for interruptible springs, timed transitions and animated painter values. See [State, events and effects](docs/runtime.md) for timers, lifecycle and device callbacks.

## Set up from source

Run `pwsh -NoProfile -File moi.ps1 setup` once from the project root with PowerShell 7. The script selects and verifies pinned archives for Windows x64, Linux x64 or macOS (Intel and Apple silicon). It leaves existing installation folders in place. Set `MOI_SDK` to change the default `$HOME/.moi/sdk` location. Only Windows hosts can build desktop apps. All three hosts can target Android.

The build uses Chez 10.4.1, SDL 3.4.22, SQLite 3.55.0 for database apps, Corretto JDK 17, Gradle 8.11.1, Android Gradle Plugin 8.9.2, Android SDK 35, NDK r28c and CMake 3.22.1. The first build bootstraps the compiler from the portable boot files, generates target headers and boot images, then downloads Gradle dependencies. Subsequent builds reuse this work. Build one ABI at a time.

## Edit, build and run

Run `moi dev Counter -Target windows` or `moi dev Counter -Serial DEVICE_ID` for ARM64 Android. Save a Scheme file to update the running app. [Hot reload](docs/development.md) preserves compatible models and keyed UI state and reports compile errors in your terminal. In a second terminal, use `moi repl -Target windows` to evaluate Scheme or `moi inspect -Target windows` to see the [live UI tree](docs/development.md#repl-and-inspector).

Use `./moi.ps1 help` to see the commands. `./moi.ps1 check` compiles the program for the host without packaging it. Pass `-Target arm64-v8a` or `-Target x86_64` to check cross-compilation. `./moi.ps1 test` runs the deterministic Scheme tests and performance comparison checks. These commands and builds run without Python. The emulator helper and integration suites still use Python 3.11 or later. Existing `python tools/setup.py` and `python tools/moi.py` commands work through PowerShell 7.

Edit the two captions in `greet` in [examples/hello.ss](examples/hello.ss) and rebuild to change the text on screen. The build sets environment variables only for its child processes.

```powershell
./moi.ps1 doctor
./moi.ps1 run -Target windows
./moi.ps1 run examples/form.ss -Target windows
./moi.ps1 build
./moi.ps1 build -Target x86_64
```

The default build creates `build/moi-arm64-v8a.apk`. The emulator build creates `build/moi-x86_64.apk`. Both require Android 8.0 or later. To install and launch on a connected ARM64 device, use `./moi.ps1 run -Serial DEVICE_ID`. Substitute the ID printed by `doctor`. The command replaces an installed moi sample signed with the same debug key.

The Windows build also creates `build/moi-windows-x64.zip`. Extract the bundle and run `moi.exe` with its DLLs, boot files and `content` directory together. Tap the mascot twice, open **Motion**, then return to **Hello**. The tap count should still be two.

Try [Daybreak](examples/daybreak/README.md), a daily planner with local storage, animated task lists and a landscape that shifts from day to night. Run `./moi.ps1 run examples/daybreak -Target windows` or build its Android APK with `./moi.ps1 build examples/daybreak`.

## Create a project

```powershell
./moi.ps1 new Counter -Name "Tap Counter" -Id com.example.counter
./moi.ps1 test Counter
./moi.ps1 check Counter
./moi.ps1 run Counter -Target windows
./moi.ps1 build Counter
```

Set `appearance` in `Counter/main.ss` to `t:night`, `t:day`, `t:high-contrast` or a [custom theme](docs/themes.md). The starter resolves spacing, title size and control colors from this value.

Open `Counter/main.ss` for the declarative view, `Counter/app/model.sls` for state transitions, and `Counter/tests/model.ss` for the first test. The tests run in Chez without opening a window. Add more `.ss` files under `tests/` to run them in filename order, each in a fresh process. See the [runtime guide](docs/runtime.md) for effects and timers.

Put images, fonts and other files for distribution in `Counter/assets/`. The builder packages that directory on both platforms. See the [asset guide](docs/canvas.md#project-assets) for loading files and the [Unicode example](docs/canvas.md#unicode-labels) for using a custom font.

Edit `moi.json` to change the title and Android launcher label (`name`), Android application ID (`id`), Android PNG (`androidIcon`) or Windows ICO (`windowsIcon`). Icon paths are relative to the project. Replace the generated icons or omit their keys to use the framework defaults. The default generated ID is for development. Give each project a unique ID to install it separately. The APK uses the same internal Java activity class for every ID.

Pass the directory or its `main.ss` to check, build or run. Output files use the same paths as the demo. The generator refuses to overwrite an existing destination.

For a single-file experiment, use a Scheme extension.

```powershell
./moi.ps1 new examples/counter.ss
./moi.ps1 run examples/counter.ss -Target windows
./moi.ps1 build examples/counter.ss
```

Each build replaces the output for that target. Omit the filename to build the original demo again. Standalone files use the demo ID. Use the CLI to refresh Scheme assets before packaging.

## How it works

1. [tools/moi.ps1](tools/moi.ps1) builds native Chez on the host and generates cross-compiler patches for other architectures. [Chez whole-program compilation](https://cisco.github.io/ChezScheme/csug/system.html) links the [moi libraries](scheme/moi.sls), the selected app and its local libraries into a target-specific `app.boot`. The compiler stays on the host.
2. [native/main.c](native/main.c) registers C functions and loads `petite.boot` and `app.boot` from the APK or from the executable directory. [CMake](native/CMakeLists.txt) builds the Android kernel from the matching Chez source. The Windows host links the Chez DLL.
3. [The demo model](examples/demo/model.sls) handles input, timers and device readings. `(ui:run initial update view)` reconciles the element tree when the model changes and uses the responsive canvas automatically. Touch and mouse events use the same logical coordinates as drawing. Existing apps keep their 360 × 640 canvas by default.
4. [native/platform.c](native/platform.c) provides power and sensor readings. [Android services](native/android/services.c) use JNI to post haptic feedback to [MoiActivity](android/app/src/main/java/org/moi/scheme/MoiActivity.java). The [Windows adapter](native/windows/services.c) leaves haptics and Android permissions unavailable. Lifecycle callbacks record transitions without calling Scheme from a foreign thread.

The demo needs no runtime permission. The optional `request-permission` procedure reports `granted`, `denied`, `busy` or `unavailable`. Declare any needed permission in the manifest of the app using it. One request may be pending. Results are delivered on the Scheme loop.

## Libraries

See [native services](docs/services.md) for private files, atomic saves, SQLite databases with transactional migrations, a [camera preview](examples/camera.ss), clipboard access and gamepads.

The optional macros expand when Chez compiles the program. Keep using ordinary procedures wherever they read more clearly.

| What you want to do | Forms | Example |
| --- | --- | --- |
| Change individual fields in an immutable record | [`moi:define-model`](docs/runtime.md#immutable-models) | [Mascot state](examples/demo/model.sls) |
| Bind an event’s payload and schedule work conditionally | [`moi:event-case`, `moi:effects`](docs/runtime.md#matching-messages) | [Daybreak timers and haptics](examples/daybreak/main.ss) |
| Group modifiers, compose keyed lists and declare reusable views | [`ui:with`, `ui:for`, `ui:define-component`](docs/ui.md#modifiers-components-and-lists) | [Task list](examples/daybreak/day/agenda.sls) |
| Scope several drawing operations together | [`c:with`](docs/canvas.md#scoped-drawing) | [Balloon animation](examples/daybreak/day/sky.sls) |

Use the `ui:` and `c:` import prefixes when combining the UI and canvas libraries. Both provide a `with` form with syntax specific to their operations.

Use `(prefix (moi ui) ui:)` for declarative views or `(prefix (moi ui tree) ui:)` for headless control tests. Use `(prefix (moi) moi:)` for drawing directly, timers and device services. The prefix is your choice. Use `(prefix (moi android) android:)` for `android:request-permission`. The narrower `(moi draw)` and `(moi device)` imports are also available. A project can keep `(counter model)` in `counter/model.sls` beside its entry file. Build outputs stay outside the source tree. Libraries under `(moi private ...)` are internal.

Use `(prefix (moi canvas) c:)` and `(prefix (moi layout) l:)` for responsive apps. The [canvas guide](docs/canvas.md) covers rendering backends, safe areas, PNG images, Unicode text, gradients and transforms. The [layout guide](docs/layout.md) shows how to share keyed rows, columns and stacks between painting and hit testing.

Scripts without an initial import use the 0.1 names in a local scope. To migrate, add the imports and qualify the calls.

## Versioning

moi follows [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html), beginning with `0.1.0`. The `v` in Git tags such as `v0.1.0` is a tag prefix.

The public interface covers the documented commands, project settings, [Scheme macros](#libraries), [runtime contract](docs/runtime.md), [canvas](docs/canvas.md), [layout](docs/layout.md), [UI controls](docs/ui.md), [motion](docs/motion.md), [themes](docs/themes.md) and the following Scheme procedures in [(moi)](scheme/moi.sls) and [(moi android)](scheme/moi/android.sls).

| Procedures | Contract |
| --- | --- |
| `(run initial update view [on-error])` | Own an app model and render on change. See the [runtime contract](docs/runtime.md) for events, effects, timers and failure records. |
| `(run-app draw tap)` | Calls `(draw elapsed-seconds)` for a frame and `(tap x y)` for input. Drawing returns the redraw interval in seconds. |
| `(clear rgb)`, `(rect x y width height rgb)` | Clear or fill a rectangle on the current canvas using a packed RGB integer. |
| `(text x y scale rgb label)`, `(center y scale rgb label)` | Draw ASCII text at a position or centered horizontally. |
| `(seconds)`, `(log-line message)` | Read elapsed seconds or send a string to the application log. |
| `(battery)`, `(accelerometer)`, `(close-sensor)` | Return a percentage or an XYZ vector in m/s², respectively. Return `#f` when unavailable. Close the sensor when sampling ends. |
| `(haptic)`, `(request-permission name callback)` | Request tap feedback or deliver a permission result as described above. |

During initial development (`0.y.z`), the API is unstable. Compatible fixes increment the patch number. Features, deprecations and breaking changes increment the minor number and reset the patch to zero. Release notes must identify breaking changes. Version `1.0.0` marks the first stable API. From then on, incompatible changes require a major release, compatible features and deprecations require a minor release, and compatible fixes require a patch release.

## Verification

See the [stability report](docs/stability.md) for the archived v0.1.0 measurements and the results after the diagnostics fix.

The [Stability workflow](.github/workflows/stability.yml) runs the Windows tests, builds both Android packages and verifies their signatures, assets and alignment on pushes and pull requests. The emulator checks below run separately. Use the same Android debug keystore when updating an installed demo. Android rejects updates signed with another key.

Run `pwsh -NoProfile -File tests/projects.ps1` to generate a sample project, run its tests, check existing-file protection and verify its title and package metadata. It builds a Windows bundle and an x86-64 APK in the usual output locations.

Use `pwsh -File tests/themes.ps1` for Windows pixel checks of the three palettes, nested themes and opaque fallback. Starting with the installed demo on Hello in Night mode, run `pwsh -File tests/theme-demo.ps1 -Serial emulator-5582` with PowerShell 7.4 or newer to cycle all three presets and check focus, the tap count and the rendered background on a dedicated Android emulator.

Use `pwsh -File tests/animation.ps1` on Windows or append `-Serial emulator-5582` for the Android 11 test emulator. The app checks that painted values and geometry agree, only model changes rebuild the view, and enabling reduced motion snaps to the destination.

Use `pwsh -File tests/access.ps1` for Windows accessibility and keyboard checks. Use `pwsh -File tests/ui-android.ps1 -Serial emulator-5582 -ExpectKeyboard` for the Android 11 form test. See the [UI guide](docs/ui.md#accessibility) for the controls each bridge exposes and the limits of these checks.

Run `pwsh -File tests/canvas.ps1` for pixel checks of clipping, gradients, paths, PNGs, multilingual labels and a local TrueType font. This Windows-only fixture uses Arial from the local Windows installation. The demo uses system fonts and ships no font files.

Run `python tests/windows.py` to build and unpack the Windows ZIP, capture three software-rendered frames, test the starter generator and exercise sensor and permission logic with mocks. The test injects a missing boot file, an empty boot file and a Scheme exception in a temporary copy. It checks each diagnostic and exit code in turn.

Android tests install the sample, force-stop it between cold launches and send taps on a dedicated 720 × 1280 emulator. Let the emulator finish booting and unlock it first. Run the test in a second terminal.

| Target | Start the emulator | Run the checks |
| --- | --- | --- |
| x86-64 | `python tools/emulator.py x86_64` | `python tests/android.py emulator-5580 x86_64` |
| ARM64 with translation | `python tools/emulator.py arm64-v8a` | `python tests/android.py emulator-5582 arm64-v8a` |

The optional emulator helper reuses the AVDs in the SDK directory or installs the corresponding image on first use. The profiles use x86-64 hardware virtualization. The Google APIs images run the ARM64 binary through translation. Add `--headless` to run without an emulator window.

The tests write screenshots and startup logs to `build/checks/<target>/`.

See [Android performance checks](docs/performance.md) to compare cold launches, memory and APK size across builds.

Run `python tests/diagnostics.py emulator-5580` to check the Android error log. A separate `org.moi.scheme.failure` package raises an exception in its first draw callback. The test looks for exactly one Scheme error in that app's logcat output. Missing and empty boot assets are reported by filename on both platforms.

Run `python tests/stability.py emulator-5580 x86_64 --pages 4096` on the dedicated Android 11 profile for five cold launches and a background process kill. The test checks that a new process boots Chez, accepts a tap and opens Motion. In-memory state resets after process death. Use `--apk-dir dist/v0.6.0` to test an archived build. The JSON report in `build/stability/` includes the APK hash, Android launch time, elapsed time to the Chez heap-ready log and proportional set size (PSS) one second later. Older reports used the post-GC marker for `scheme_ms`. Rerun both builds to compare identical milestones.

Run `python tests/permissions.py emulator-5580` on the English Android 11 profile to test real system dialogs. The test builds a separate `org.moi.scheme.permission` APK that requests activity recognition without reading activity data. It checks interruption, denial, grant and repeat requests, then clears the disposable app's data and permission state. Android 11 can leave a system dialog open after the caller is killed. The test dismisses that prompt before relaunching the fixture.

Run `python tests/apks.py` to check the signatures, ZIP and ELF alignment, boot images and package identity of both demo APKs. Use `--apk-dir dist/v0.6.0` for archived builds. For runtime coverage, start `python tools/emulator.py 16k` and wait for Android 15 to finish booting. Run these checks one at a time in a second terminal. The test verifies the emulator reports 16,384-byte pages before launch.

```powershell
python tests/stability.py emulator-5584 x86_64 --pages 16384
python tests/stability.py emulator-5584 arm64-v8a --pages 16384
```

The CLI produces debuggable APKs for development. The Android demos attached to GitHub releases from 0.1.3 onward have debugging disabled. Both variants use the local Android debug key for demo upgrades. They are unsuitable for store distribution. Third-party notices ship in the APK assets and Windows ZIP.

Maintainers can run `pwsh -NoProfile -File tools/package-demo.ps1` to build both variants and check their debugger flags, signing certificates and boot files. The script writes the non-debuggable demos to `build/distribution/`. Pass `--apk-dir build/distribution` to `tests/android.py` to exercise those exact APKs.
