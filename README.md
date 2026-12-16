<p align="center">
  <a href="https://github.com/moi-meta"><img src="https://raw.githubusercontent.com/moi-meta/.github/main/profile/horizon.svg" width="100%" alt="moi — the mint pixel robot at sunrise over a mountain lake"></a>
</p>

**moi is a reactive UI framework built with Chez Scheme and SDL3.** Write your model, event handlers and views once in Scheme. Build for Android and Windows, or try the [Linux](docs/linux.md) and [macOS](docs/macos.md) desktop previews.

[Install](#installation) · [Create a project](#create-a-project) · [VS Code and Zed](docs/editors.md) · [Live development](docs/development.md) · [Guides](#guides) · [Downloads](https://github.com/moi-meta/moi/releases/latest) · [Release notes for 0.53.0](CHANGELOG.md)

<p align="center">
  <img src="docs/daybreak.png" width="240" alt="Daybreak task list at sunrise with a hot air balloon above the mountains">
  <img src="docs/daybreak-night.png" width="240" alt="The same Daybreak tasks under a starry night sky">
</p>

**[Daybreak](examples/daybreak/README.md)** is a daily planner built with moi. It combines an animated landscape, a calendar and an editable task list with local storage. Explore the [model](examples/daybreak/day/model.moi), [view](examples/daybreak/day/view.moi) and [animations](examples/daybreak/day/sky.moi), or [download the demo](examples/daybreak/README.md#downloads).

## Installation

The installer verifies the latest stable release and prepares Chez Scheme for editing, checking and testing. Fresh Windows x64 installations use a prebuilt toolchain. Linux and macOS compile Chez from source. All three run the same [Scheme CLI](docs/toolchain.md). Windows needs no Bash, and Linux and macOS need no PowerShell.

Your first build downloads the tools for its target. Allow several GB for Android, or run `moi setup` ahead of time.

| Build host | Prerequisites | App targets |
| --- | --- | --- |
| Windows x64 | Visual Studio 2022 with **Desktop development with C++** and the Windows SDK | Android and Windows x64 |
| Linux x64 | glibc, a C compiler, Make, curl, tar, unzip, zlib development files and libcrypto.so.3 | Android and [Linux desktop preview](docs/linux.md) from source |
| macOS on Intel or Apple silicon | Xcode Command Line Tools, CMake and Ninja. Some Android tools may require Rosetta on Apple silicon. | Android and [macOS desktop preview](docs/macos.md) from source |

**Windows PowerShell 5.1 or PowerShell 7**

```powershell
irm https://raw.githubusercontent.com/moi-meta/moi/main/install.ps1 | iex
```

**Bash or Zsh on Linux and macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/moi-meta/moi/main/install.sh | sh && . "$HOME/.moi/env"
```

**Fish on Linux and macOS**

```fish
curl -fsSL https://raw.githubusercontent.com/moi-meta/moi/main/install.sh | sh && source "$HOME/.moi/env.fish"
```

The [PowerShell](install.ps1) and [Unix](install.sh) installers put the SDK in `$HOME/.moi/sdk` and the launcher in `$HOME/.moi/bin`. The commands above activate `moi` in the current shell and configure future sessions. Rerun the same command to upgrade. To reuse an SDK directory, [set `MOI_SDK`](docs/projects.md#sdk-locations) before installing.

## Create a project

```sh
moi doctor
moi new Counter -Name "Tap Counter" -Id com.example.counter
moi test Counter
moi build Counter
```

Open `Counter/main.moi` with the [VS Code or Zed extension](docs/editors.md) for completion, navigation and diagnostics. Run `moi fmt Counter --check` and `moi lint Counter` before committing.

The starter includes a view, a model and a test that runs without opening a window. The default build prints the path to an ARM64 Android APK. Android apps require Android 8.0 or later.

| Run on | Command |
| --- | --- |
| Windows x64 | `moi run Counter -Target windows` |
| macOS on Intel or Apple silicon | `moi run Counter --target macos` |
| ARM64 Android phone | `moi run Counter -Serial DEVICE_ID` |
| x86-64 Android emulator | `moi run Counter -Target x86_64 -Serial EMULATOR_ID` |

For Android, enable USB debugging on the phone or start an emulator. Replace the ID with the serial from `moi doctor`. The [project guide](docs/projects.md) covers app names, icons, package IDs, assets and build outputs.

## Packages

Start with the included catalog or browse the [live package explorer](https://moi-meta.github.io/moi-registry/). Packages download when explicitly added or when restoring a project that uses them. A default app needs no package service.

```sh
moi search color
moi info moi-swatches
moi add moi-swatches --project Counter
```

Import `moi-swatches:swatches` to use the controls. The CLI pins the UI library and its `moi-spectrum` dependency in `moi.json`. Commit this file to keep builds reproducible. Use `moi update moi-swatches` inside the project to request an upgrade, or `moi update` to upgrade stable registry dependencies together. Install test libraries with `moi add moi-test --dev`.

[Browse packages](https://moi-meta.github.io/moi-registry/) · [SDK snapshot](registry/registry-v1.json) · [Publish your own](docs/plugins.md) · [Run an independent registry](https://github.com/moi-meta/moi-registry/blob/main/CONTRIBUTING.md)

## Build a release

```sh
moi build Counter --release
moi package Counter --format aab
moi build Counter --release --target windows
moi build Counter --release --target macos
```

Set your application version in `moi.json`. Android produces an ARM64 APK or App Bundle. Configure [signing](docs/distribution.md#signing) to obtain signed files. Windows builds a [portable ZIP](docs/distribution.md#windows) with a console-free executable. On a Mac, the ZIP contains an [ad-hoc signed app](docs/macos.md) for the host CPU.

To reclaim build space, preview with `moi clean --dry-run` and run `moi clean`. This [removes intermediate files](docs/projects.md#clean-build-outputs) for the active SDK and keeps release packages. Add `--cache` to clear compiled Scheme objects too.

## Edit a running app

Start `moi dev Counter -Target windows` on Windows or `moi dev Counter -Serial DEVICE_ID` for an ARM64 phone. Leave the command running.

1. Tap **Add one** twice.
2. In `Counter/main.moi`, change **Add one** to **Add ten**. In `Counter/app/model.moi`, change `(+ count 1)` to `(+ count 10)`. Save both files.
3. The button changes and the count stays at **2**. Tap **Add ten** to reach **12**.

Hot reload keeps the current model. If you keep the edit, [update the test](docs/development.md#try-a-live-edit) too. In a second terminal, you can [inspect the UI or open the application REPL](docs/development.md#start-a-session) in the running app.

### Find the code behind a control

Run the first command, then click **Add ten** to open the call that created it in Zed. Use `--editor code` for VS Code. Omit `--target windows` when inspecting an ARM64 phone.

```sh
moi inspect --target windows --pick --editor zed
moi inspect --target windows --output frames.html
moi inspect --target windows --reset
```

For a [repeated Daybreak task](examples/daybreak#inspect-a-task), the [picker](docs/development.md#pick-a-control) identifies its key path, component and individual painted regions. Use `--site definition` or `--site painter` to follow the same selection to its shared code.

Open `frames.html` to [trace a rebuild](docs/development.md#trace-a-rebuild) from a model update or signal change, follow its readers and inspect layout constraints. You can also [preview a component](docs/development.md#preview-a-component) with sample data and [slow down animations](docs/development.md#slow-down-motion). These tools run in the development host and stay out of packaged applications.

## A counter in moi

The [single-file counter](examples/minimal.moi) shows the whole event path. The button sends `(increment)`, `update` returns the next count and `view` describes the interface for that count. Each [import](docs/language.md#imports) uses its last path segment as the namespace. Use `ui/` for controls and `view/` for composition and the application loop.

```scheme
(import
  moi/ui
  moi/view)

(defevent update [count event]
  [(increment) (+ count 1)]
  [else count])

(defview view [count]
  (view/inset :page 20
    (ui/column (options (gap :md))
      (ui/spacer (key :top))
      (ui/text (format "Count  ~a" count))
      (ui/button "Add one" (on-click '(increment)))
      (ui/spacer (key :bottom)))))

(view/run 0 update view)
```

Save it as `Count.moi` and run `moi check Count.moi`. Use `moi run Count.moi -Target windows` to open a desktop window or `moi build Count.moi` to make an Android APK. Standalone scripts share the mascot demo’s Android package ID.

### Update one part of a view

With moi 0.40.0 or later, import `moi/reactive` alongside `moi/ui` and `moi/view`. Earlier SDKs use the [explicit cell and builder APIs](https://github.com/moi-meta/moi/blob/v0.39.0/docs/reactive.md).

```scheme
(defsignal clicks 0)
(defcomputed caption (format "Clicks  ~a" @clicks))

(defmemo counter []
  (ui/button @caption (on-click '(increment))))
```

In the event handler, call `(reactive/update! clicks add1)`. The button reads `@caption` inside `defmemo`, so a click can update it without rebuilding the page. See the [complete signal counter](examples/signals.moi) and [reactivity guide](docs/reactive.md).

## Guides

| Topic | What you can do |
| --- | --- |
| [Projects and CLI](docs/projects.md) | Configure a project, package assets and choose a build target. |
| [Editors and language server](docs/editors.md) | Read signatures and examples on hover, jump from a view into Scheme and format files in VS Code or Zed. |
| [Hot reload, REPL and inspector](docs/development.md) | Change a running app, evaluate Scheme and inspect focus and layout bounds. |
| [Opt-in Scheme syntax](docs/syntax.md) | Compare a reducer in both styles and try destructuring, pipelines and multi-arity functions. |
| [State, events and effects](docs/runtime.md) | Update the model, schedule timers and handle lifecycle events and failures. |
| [UI and effect helpers](docs/runtime.md#choosing-a-helper) | Compose timers and worker cancellation, animate a sheet, and scroll titles that overflow. |
| [Controls](docs/controls.md) | Connect switches, radios, sliders and progress indicators to a model or signal. |
| [Signals and computed values](docs/reactive.md) | Track dependencies, batch changes and update memoized components alongside an immutable model. |
| [UI](docs/ui.md) and [layout](docs/layout.md) | Compose keyed controls, handle gestures and keyboard input, and test a view without a window. |
| [Views with named properties](docs/views.md) | Style text and cards, send messages from icon buttons and preserve identity when items move. |
| [Navigation](docs/navigation.md) | Manage screen stacks, tabs, Back gestures, modal layers, deep links and restored state. |
| [Themes](docs/themes.md) and [motion](docs/motion.md) | Customize colors, typography and spacing. Animate transitions with interruptible springs. |
| [Profiling](docs/profile.md) | Capture a timed run or inspect recent frames, builds, layout, drawing, memory and GC in a live session. |
| [Platform hosts](platforms/) | See how the SDK supplies the Android project and desktop adapters for every app. |
| [Write a plugin](docs/plugins.md) | Create a Scheme, UI or native package, then publish a reproducible ZIP with a checksum. |
| [Application language](docs/language.md) | Write `.moi` applications with named views, event handlers, dotted field reads and imported Scheme libraries. |
| [Libraries](docs/libraries.md) and [distribution](docs/distribution.md) | Share Scheme and native plugins, pin dependencies, sign Android releases and diagnose callback failures. |
| [Canvas](docs/canvas.md) and [renderers](docs/renderer.md) | Draw gradients, SVG, animated GIFs, paths and Unicode text. Try glass, shadows and custom shaders. Compare the default renderer with SDL GPU. |
| [Background work and networking](docs/async.md) | Run cancellable jobs, move SQLite off the UI thread, parse JSON and use HTTP or WebSockets. |
| [Windows and displays](docs/windows.md) | Manage fullscreen and monitor changes, and draw a preview in a second desktop window. |
| [Documents and dialogs](docs/documents.md) | Choose files and folders, save documents and manage Android access across restarts. |
| [System integration](docs/integration.md) | Send local notifications, share text and add desktop menus and tray actions. |
| [Android media controls](docs/media-session.md) | Publish now-playing information and handle lock screen controls while music plays in the background. |
| [System integration](docs/system.md) | Read appearance, accessibility and locale preferences, respond to changes and open web links. |
| [Native capabilities](docs/capabilities.md) | Compare Windows, Android, Linux and macOS support and check what your app linked with `moi/system`. |
| [Native services](docs/services.md) | Play audio and video, store files, migrate SQLite databases, capture photos and read gamepads, clipboard data and sensors. |

SDL GPU is opt-in. Try `moi build Counter -Renderer gpu`. In [release tests](docs/performance.md#launch-and-frame-times), Daybreak started 173 ms sooner with OpenGL ES on a Galaxy A34 and used 78 MiB less peak memory than with SDL GPU. Direct3D 11 started sooner on the Windows test machine. The report also covers Folio search and Sona’s library over paused video.

## Examples

All examples use the [`.moi` application language](docs/language.md). Start with the [counter](examples/minimal.moi) for a single file or [Daybreak](examples/daybreak) for a full app with separate model, view and storage modules.

- [Tasks](examples/tasks) · Compare a card written with named properties and explicit constructors. Toggle completion, star a task and reverse the list to see keyed motion.
- [Daybreak](examples/daybreak#completion-sound) · Organize tasks and opt into a two-note completion chime with [moi-sound](https://github.com/moi-meta/moi-sound).
- [Relay](examples/relay) · Count primes on two Chez threads, report through a bounded inbox and cancel mid-run.
- [Palette](examples/palette) · Pick a shade and copy its hex value. It pairs a native color package with a reusable set of swatch buttons.
- [Sona](examples/sona) · Browse a local media folder, build a queue and pin the library beside your music or video. Switch between light and dark glass controls. The [app](examples/sona/sona/app.moi) uses [moi-playback](https://github.com/moi-meta/moi-playback), [moi-metadata](https://github.com/moi-meta/moi-metadata) and [moi-mpv](https://github.com/moi-meta/moi-mpv). See [adding media to a project](docs/libraries.md#migrating-media-projects).
- [Studio](examples/studio.moi) · Plan a rehearsal with a calendar, room grid and responsive split view.
- [Reading log](examples/reading.moi) · Switch themes and track pages or minutes with keyboard, touch and accessibility actions.
- [Mascot demo](examples/hello.moi) · Drag the robot, switch themes and watch live sensor readings. [Download the Windows and Android builds](https://github.com/moi-meta/moi/releases/latest) or [compare the three themes](docs/themes.md#try-the-mascot-demo).
- [Folio](examples/folio) · Edit and search a local SQLite notebook, move notes between folders and restore a draft after restarting.
- [Characters](examples/characters) · Compare graphemes and Unicode code points as you type. See how a timer, a cancellable worker, a sliding result and a scrolling label fit together.
- [Tally](examples/tally) · Count words or folder entries, pop out a live report on desktop and save it through the system picker.
- [Text editor](examples/editor.moi) · Try multiline Persian and Arabic input, selection, validation and password masking.
- [Theme studio](examples/themes.moi) · Adjust a theme while preserving field contents and focus.
- [Virtual list](examples/list.moi) · Scroll through 10,000 rows and select an item.
- [Form](examples/form.moi) · Try text input, keyboard navigation and accessibility actions.
- [Camera](examples/camera.moi) · Request access, preview a frame and save a PNG.

For a fresh install of the **Android mascot demo**, choose `moi-arm64-v8a.apk` for a phone or `moi-x86_64.apk` for an x86-64 emulator. To upgrade a copy originally installed from releases 0.1.1 through 0.7.0, use the matching `moi-legacy-*.apk` to keep the same signing key.

## Verification

Run `moi test Counter` for your project. From the SDK checkout, use `moi test --suite list` to discover [integration suites](docs/testing.md#integration-runner) and `moi test --suite runner` to check the harness. To work on moi itself, see [building from source](docs/projects.md#building-from-source) and [testing the framework](docs/testing.md). The [Stability workflow](.github/workflows/stability.yml) covers host builds and packages. Device checks run separately.

## License

The moi framework, documentation and original example code are available under the [MIT License](LICENSE). Windows and Android builds include the framework license in `NOTICES.txt`.

Third-party code, fonts and other assets retain their own licenses. See the [package directory](https://github.com/moi-meta/moi-registry/blob/main/PACKAGES.md#distribution-and-terms) for the notices shipped with separately versioned packages.

## Versioning

moi follows [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html), starting with `0.1.0`. Git tags use a `v` prefix, as in `v0.11.1`.

- **Before 1.0.0**, compatible fixes increment the patch number. Features, deprecations and breaking changes increment the minor number and reset the patch to zero. The [release notes](CHANGELOG.md) identify breaking changes.
- **From 1.0.0**, incompatible changes require a major release, compatible features and deprecations require a minor release, and compatible fixes require a patch release.

The public API covers the documented CLI commands, project settings, [runtime behavior](docs/runtime.md) and [Scheme procedures and macros](docs/runtime.md#public-libraries). Libraries under `(moi private …)` are internal. See the [roadmap](PLAN.md) for milestone status.
