# Projects and the moi CLI

[Install the SDK](../README.md#installation) to use `moi` from any directory. The examples below assume you run commands from the parent of `Counter/`. Use `moi help` to see the command list.

## Read guides offline

Run `moi docs` to see the active SDK version, its local directory and the available topics. Read `moi docs index` for the guided tour, `moi docs language` for application syntax or `moi docs views` for named UI properties. Each topic prints the Markdown from that SDK. Follow relative links from the corresponding file in its `docs/` directory. The same SDK directory contains runnable `examples/` and public libraries under `scheme/`.

Run the command from the project root to respect a [pinned SDK](#pin-a-project-to-an-sdk). Once that SDK is installed, reading a guide needs no network, build or device.

## Project structure

```sh
moi new Counter --name "Tap Counter" --id com.example.counter
```

```text
Counter/
├── AGENTS.md        App conventions and guidance for coding assistants
├── main.moi         Entry point, theme and view
├── app/
│   └── model.moi    Initial state and update function
├── tests/
│   └── model.moi    Headless model tests
├── assets/          Files to bundle with the app
├── icon.png         Android and default macOS icon
├── icon.ico         Windows application icon
└── moi.json         Application name, ID and build settings
```

Read the [application language guide](language.md) for field access, imports and migration. Start with the [view](../tools/starter/main.moi) and [model](../tools/starter/app/model.moi). The view imports `app/model` from `app/model.moi` and calls `model/update`. For another library, declare `(library (app settings) ...)` in `app/settings.moi` and import `app/settings`. The SDK supplies the Android activity, desktop entry points and SDL3 integration.

Set `appearance` in `main.moi` to `theme/night`, `theme/day`, `theme/high-contrast` or a [custom theme](themes.md). Put images and fonts in `assets/`. All targets package these files under `content/`. For example, load `assets/art/robot.png` as `"art/robot.png"` with the [canvas API](canvas.md#project-assets). Use [app-private storage](services.md#app-files) for data that changes at runtime.

### Coding assistants

`moi new Counter` copies an editable [`AGENTS.md`](../tools/starter/AGENTS.md) into the project root. It describes the application language, model and event loop, includes a small tested feature change and points to local guides by task. Open the project directory in an assistant that reads `AGENTS.md`. For other tools, attach the file or ask the assistant to read it first.

Add your own architecture decisions, test commands and target constraints as the app grows. Keep the file in version control. The SDK only creates it when generating a new directory. Builds and updates leave your edits alone, and the guide stays outside packaged assets.

For an existing app, run `moi docs agents` to print the starter guidance. Copy the relevant sections into your own file. For a [package](plugins.md) use `moi docs package-agents` instead. Both commands print to standard output and leave the project untouched. A single-file command like `moi new Sketch.moi` creates only the requested file.

## Project settings

For alternate stores or editions, declare [distribution flavors](distribution.md#distribution-flavors) in `moi.json`. Use the same `--flavor` for package edits, checks and builds. Set `androidRepositories` to approve exact custom Maven groups and `androidTargetSdk` to select 35 or 36. See the [two-provider app](../tests/fixtures/distributions/README.md) for a desktop base with Android editions.

The generator writes `moi.json`. This example adds the optional `renderer` setting.

```json
{
  "name": "Tap Counter",
  "id": "com.example.counter",
  "version": "0.1.0",
  "versionCode": 1,
  "androidIcon": "icon.png",
  "windowsIcon": "icon.ico",
  "renderer": "default"
}
```

| Key | Meaning |
| --- | --- |
| `name` | Required. The Android launcher label and desktop window title. Defaults to the directory name during generation. |
| `id` | Required. The Android application ID. Use at least two dot-separated segments. Each begins with an ASCII letter and may contain letters, digits and underscores. Choose your own ID before distributing an app. |
| `androidIcon`, `windowsIcon` | Optional PNG and ICO paths relative to `moi.json`. Omit a key to use the framework icon on that platform. |
| `macosIcon` | Optional square PNG for the app bundle, relative to `moi.json`. Defaults to `androidIcon` or the framework mascot. |
| `fileTypes` | Optional map of [document MIME types and extensions](#open-files-from-the-operating-system) for an app that accepts files. |
| `linkScheme` | Optional lowercase custom URI scheme for [Android deep links](navigation.md#platform-delivery), such as `moi-folio`. |
| `version` | Application SemVer, initially `0.1.0` for a new project. Used as the Android version name. macOS uses the three numeric components as the short version. |
| `versionCode` | Independent Android integer from 1 to 2100000000. Also used for the macOS bundle build number. New projects start at 1. Increase it on each release. |
| `executable` | Optional desktop release executable name without an extension. Defaults to the last part of the application ID. Use up to 63 ASCII letters, digits, underscores or hyphens, beginning with a letter or digit. |
| `dependencies` | Optional map of [pinned Scheme libraries](libraries.md). Validate with `moi deps Counter`. |
| `androidOptimization` | Optional [Android release settings](distribution.md#shrinking-and-crash-reports). Each boolean defaults to `true`. Flavors can override individual fields. |
| `androidReleaseExclude` | Optional list of asset patterns to omit from [release APKs and bundles](distribution.md#android). |
| `renderer` | Optional. Choose `default`, `gpu` or `software`. A command-line `--renderer` overrides the project for that invocation. See [renderer selection and fallback](canvas.md#choosing-a-renderer). |

Older projects inherit the framework value for each omitted version setting. When migrating a shipped app, choose a code higher than the last one installed. The CLI rejects unknown keys. Change the settings in `moi.json` after generation. `--name` and `--id` apply only to `new`. Two builds with different names and the same ID still refer to the same Android app.

## Check, test and run

| Command | Result |
| --- | --- |
| `moi doctor` | Check SDK files and build tools, then list ADB devices and serials. |
| `moi check Counter` | Compile the Scheme program for the host without packaging. Add `--target arm64-v8a` or `--target x86_64` to check cross-compilation. |
| `moi test Counter` | Run the `.moi` and `.ss` files directly under `tests/` in filename order, each in a fresh Chez process. |
| `moi test Counter --filter counter` | Select named tests containing “counter”, ignoring case. See [testing an app](testing.md#testing-an-app). |
| `moi build Counter` | Build an ARM64 Android APK. The command prints its location. |
| `moi build Counter --release` | Create a non-debuggable Android [release APK](distribution.md#android). |
| `moi package Counter --format aab` | Build an Android App Bundle. See [signing settings](distribution.md#signing). |
| `moi build Counter --release --target windows` | Create a GUI executable and a portable [release archive](distribution.md). |
| `moi run Counter --serial DEVICE_ID` | Build, install and launch on an authorized ARM64 device. |
| `moi run Counter --target x86_64 --serial EMULATOR_ID` | Build, install and launch on an x86-64 emulator. |
| `./moi run Counter --target linux` | Run the [Linux x64 desktop preview](linux.md) from a source checkout. |
| `moi run Counter --target macos` | Run on a Mac with the native Intel or Apple silicon toolchain. |
| `moi build Counter --target macos --release` | Package a [macOS app](macos.md) with its private resources and an ad-hoc signature. |
| `moi run Counter --target windows` | Build and open the desktop app on Windows x64. |
| `moi dev Counter --target windows` | Start a live session. See [hot reload, inspection and the REPL](development.md) for all targets. |

For Android, substitute the serial shown by `moi doctor`. If a phone appears as `unauthorized`, unlock it and accept the USB debugging prompt. With several devices connected, use `--serial` to select one.

Pass the project directory, `main.moi` or a legacy `main.ss` to `check`, `build`, `run` or `dev`. Omitting the path builds or runs the [mascot demo](../examples/hello.moi). Running `moi test` without a path runs the framework tests.

### Single-file experiments

```sh
moi new Sketch.moi
moi check Sketch.moi
moi build Sketch.moi
```

Use `.moi` for the [single-file counter](../examples/minimal.moi). A destination ending in `.ss`, `.scm` or `.sps` creates a copy of the [legacy Scheme template](../tools/templates/minimal.ss). The generator leaves existing files and directories untouched. A standalone script uses the demo identity `org.moi.scheme` and skips project assets. Use a project directory when you need a separate app ID or bundled files.

## Build outputs

Each build writes into the SDK’s `build/` directory, or the repository’s `build/` when using a checkout. Copy an artifact elsewhere before building another project for the same target. Build one target at a time.

| Target | File | How to use it |
| --- | --- | --- |
| `arm64-v8a` (default) | `build/moi-arm64-v8a.apk` | Install on an ARM64 Android device. |
| `macos` | `build/macos/native/moi` | Run on the build Mac. Use `--release` for an app bundle. |
| `linux` | `build/linux/native/moi` | Run on Linux x64. Use `--release` for the portable archive. |
| `x86_64` | `build/moi-x86_64.apk` | Install on a matching Android emulator. |
| `windows` | `build/moi-windows-x64.zip` | Extract the entire ZIP. Keep `moi.exe` with the DLLs, boot images and any `content/` directory. |

The CLI creates debuggable APKs for development. Android requires the same signing key for an in-place upgrade. A locally built demo can have a different signature from the GitHub download. Use a separate project ID to keep both installations and their data. See [demo packaging](testing.md#release-packages) for the non-debuggable samples.

## Clean build outputs

Run these commands from any directory. They operate on the SDK that provided the command. From a checkout, use `./moi clean`. All projects using that SDK version share these build directories.

```sh
moi clean --dry-run
moi clean --target windows
moi clean
moi clean --cache
```

The preview reports paths, file counts and logical bytes. Free space on disk can differ. Combine `--dry-run` with either option. Stop active builds and development sessions first.

Release builds stage each application ID in its own directory below `build/variants/`, with separate target and profile directories. Builds sharing a destination wait for each other. A writer that cannot get the lock within three minutes reports a busy destination. Each final archive is replaced atomically. Use the path printed by the CLI and keep each app ID unique. The SDK can share compiled libraries across projects.

- `clean` removes the intermediate directories for normal, development and release builds, including files inside those directories. It also removes Android's shared Gradle and CMake outputs and abandoned temporary runs under `build/scratch`.
- `--target windows|linux|macos|arm64-v8a|x86_64` limits cleanup to one target and leaves shared Android outputs and temporary runs alone.
- `--cache` also removes the selected Scheme compiler caches. The next build recompiles those objects. By default, moi keeps reusable libraries and automatically retains the 16 newest linked programs per build profile when the cache is idle.

Keep personal files outside the intermediate directories. Cleanup leaves `build/release/`, `dist/`, package downloads, benchmark reports, signing stores outside the build tree and installed toolchains in place. If a selected directory contains a link or a signing store, inspect the reported path before retrying.

## SDK locations

The [Windows installer](../install.ps1) or [Unix installer](../install.sh) reads the latest stable GitHub release, checks the SHA-256 digest of `moi-source.zip` against its release manifest and installs the matching SDK sources. [Setup](../tools/cli/sdk.ss) checks downloaded dependency archives against [pinned digests](../tools/packages.json) and reuses existing installation directories.

| Location | Contents |
| --- | --- |
| `$HOME/.moi/bin` | The `moi` launcher, named `moi.cmd` on Windows. |
| `$HOME/.moi/sdk` | The default toolchain and download cache. Set `MOI_SDK` before installation to use another directory. |
| `<SDK>/moi/<version>` | The installed framework, examples and build outputs for that version. |

Rerun the [installation command](../README.md#installation) to upgrade the launcher. Each launcher uses the SDK location selected during installation. Set `MOI_NO_PATH=1` before installing to manage PATH yourself. On Unix, omit the final `&& . …` or `&& source …` in that case.

Set `MOI_VERSION` to a stable version such as `0.67.0` before running the installer to select an exact release. Fresh Windows x64 installs use `moi-sdk-windows-x64.zip` when listed in the release checksums. The installer checks the SHA-256 digest before extraction. It includes the pinned Chez source, Windows compiler, Android cross-compilers and common release libraries for all three targets. Existing Chez installations stay in place. To compile from source, choose an empty `MOI_SDK` directory and set `MOI_FROM_SOURCE=1`. Linux and macOS build Chez from source.

To warm common libraries from a checkout, run `moi prepare --release --target arm64-v8a`. The [Windows SDK packer](../tools/cli/distribute.ss) runs this step against a clean source release for each target, using a prepared SDK and its verified Chez source archive.

### Pin a project to an SDK

Commit a file named `.moi-version` alongside `moi.json` containing one stable version, for example `0.67.0`. This is separate from the application version. When you pass the project to the installed CLI, it selects that version from the local SDK directory. The portable CLI selects SDKs from 0.43.0 onward. For earlier projects, use the matching checkout. If a compatible SDK is missing, set `MOI_VERSION` and run the installer once. A source checkout checks the pin and reports a mismatch. Projects without a pin use the active SDK. The editor language server uses the SDK that started it.

## Building from source

Use a checkout when modifying moi or running its integration tests. Install the [host prerequisites](../README.md#installation) and run the following from the repository root on Windows.

```powershell
.\moi.cmd setup
.\moi.cmd doctor
.\moi.cmd test
.\moi.cmd build examples/daybreak --target arm64-v8a
```

On Linux and macOS, use `./moi` in place of `.\moi.cmd`. The checkout uses the same `MOI_SDK` override and default toolchain location. Use `setup --host-only` and `prepare --host-only` for a minimal source installation, `setup --target windows`, `setup --target linux` or `setup --target macos` for native desktop tools or `setup` for all dependencies. Check a specific target with `doctor --target windows` or `doctor --target arm64-v8a`. The first build fetches missing target tools, including the NDK if a Windows project uses fragment shaders. Gradle also downloads dependencies on its first run.

For older scripts, `python tools/setup.py` and `python tools/moi.py` forward to the Chez CLI. The SDK installer, CLI and application builds work without Python.

The [host profiles](../tools/cli/sdk.ss) select Windows x64, Linux x64, macOS x64 or macOS arm64 packages. The current toolchain includes Chez Scheme 10.4.1, SDL 3.4.22 and SQLite 3.55.0. Android uses Corretto JDK 17, Gradle 8.11.1, Android Gradle Plugin 8.9.2, SDK 35, NDK r28c and CMake 3.22.1.

## Incremental builds

`moi check`, `build`, `package` and `run` reuse compiled libraries under the framework's `build/cache` directory. Set `MOI_BUILD_TRACE=1` to see library counts and boot file reuse. A change to an imported macro invalidates its consumers, even if file timestamps stay the same. An entry-only edit keeps library objects and runs the whole-program compiler again. Unchanged builds can reuse the linked Scheme application. Native packaging, notices and signing run separately.

The [Scheme planner](../tools/plan.ss) follows import sets and the application prelude. Independent groups can compile in two Chez processes. Set `MOI_JOBS=1` to serialize them. The cache checks the compiler, target, build profile, library sources, dependency identities and package pins. A missing or damaged object triggers a rebuild. Includes and unsupported headers fall back to ordinary compilation. For macros that depend on external files or environment variables, set `MOI_CACHE=off` to bypass the cache. To reclaim space, preview `moi clean --dry-run --cache` and review the [cleanup scope](#clean-build-outputs) before running `moi clean --cache`. Live sessions keep their own library identities.

For Windows, Ninja checks whether the existing native executable is current before moi initializes Visual Studio. A changed build configuration, native plugin or shader project goes through CMake. The ZIP is assembled from the current assets on every build.

## How builds work

1. The [CLI](../tools/moi.ss) prepares Chez on the host. For Android it also generates a cross-compiler and target headers.
2. For `build` and `run`, [whole-program compilation](../tools/compile.ss) links the app and its Scheme libraries into a target-specific `app.boot`. The package includes `petite.boot`. Only [live development](development.md) needs the full Chez compiler in the app.
3. [CMake](../native/CMakeLists.txt) builds the Android kernel from the matching Chez source or links the Chez DLL on Windows. The [native entry point](../native/runtime/main.c) registers foreign procedures, loads the boot files and starts Scheme on the SDL thread.
4. The [event loop](runtime.md) applies updates and effects. The [UI library](ui.md) reconciles keyed controls and draws the current view. Device calls use [platform services](services.md) behind Scheme procedures.

## Open files from the operating system

Declare only types the app can open. In `moi.json`, use concrete lowercase MIME types and lists of lowercase extensions without dots. The same extension can have several MIME aliases. A flavor can replace the whole map or clear it with an empty object.

```json
{
  "name": "Viewer",
  "id": "org.example.viewer",
  "executable": "Viewer",
  "fileTypes": {
    "audio/mpeg": ["mp3"],
    "video/mp4": ["mp4", "m4v"]
  }
}
```

Handle `(on (open-file locator) => ...)` in your update function. The app receives the message after `start` or upon returning to the foreground. Treat the string as untrusted input. Validate the format, bound reads and keep I/O off the UI thread. The host queues up to eight pending file opens and deep links together. A file locator can contain up to 8,192 UTF-8 bytes. See [Sona](../examples/sona/sona/app.moi) for a player that also accepts drag and drop.

- **Windows and Linux** — Unpack the release into its permanent location. Run `Viewer.exe --register` or `./Viewer --register` once to advertise it to the current user. Choose the default app in the operating system. Run `--register` again after an upgrade to reconcile the supported types. The latest registered executable owns the entry. An older copy cannot unregister it. Run `--unregister` before deleting the active copy. Registration adds a Windows ProgID and capabilities, or a Linux desktop entry in the user's applications directory. The Linux host refreshes the desktop database when that utility is installed. Each launch opens a new process. Pass `--open-file "absolute path"` to test delivery without registration.
- **macOS** — The signed app bundle declares viewer support. Choose the installed app in Finder's **Open With** menu. Finder open events are delivered as `open-file`. Ordinary window drops retain their own event stream.
- **Android** — The generated manifest advertises `ACTION_VIEW` for declared MIME types on `content://` URIs. Senders must include a read grant. The permission can be temporary. Use a picker when you need persistent access. Incoming file intents cannot directly open arbitrary paths or network URLs.

Omitting `fileTypes` keeps these registration features disabled. Custom URI schemes still use [open-url](navigation.md#platform-delivery).
