<p align="center">
  <a href="https://github.com/moi-meta"><img src="https://raw.githubusercontent.com/moi-meta/.github/main/profile/horizon.svg" width="100%" alt="moi — the mint pixel robot at sunrise over a mountain lake"></a>
</p>

# moi

**Build native apps with Chez Scheme and SDL3.** Describe a screen, send events to an update function and let moi draw the result. Edit a running app, jump from a control to its source, then package the saved program with the same CLI.

[Install](#installation) · [First project](#create-a-project) · [Documentation](docs/README.md) · [Packages](https://moi-meta.github.io/moi-registry/) · [Downloads](https://github.com/moi-meta/moi/releases/latest) · [Release notes for 0.71.0](CHANGELOG.md)

<p align="center">
  <img src="docs/daybreak.png" width="240" alt="Daybreak task list at sunrise with a hot air balloon above the mountains">
  <img src="docs/daybreak-night.png" width="240" alt="The same Daybreak tasks under a starry night sky">
</p>

[Daybreak](examples/daybreak) uses the same view code for both themes. Its [model](examples/daybreak/day/model.moi) decides when a task is complete. Its [app](examples/daybreak/main.moi) saves the change, triggers haptics and plays a chime if the user enabled sound.

## Installation

The installer downloads the latest stable source release, checks its SHA-256 digest and prepares Chez for editing and tests. The first build fetches missing tools for the chosen target. Android builds need several GB of disk space.

**Windows PowerShell 5.1 or PowerShell 7**

```powershell
irm https://raw.githubusercontent.com/moi-meta/moi/main/install.ps1 | iex
```

**Linux and macOS with Bash or Zsh**

```sh
curl -fsSL https://raw.githubusercontent.com/moi-meta/moi/main/install.sh | sh && . "$HOME/.moi/env"
```

**Linux and macOS with Fish**

```fish
curl -fsSL https://raw.githubusercontent.com/moi-meta/moi/main/install.sh | sh && source "$HOME/.moi/env.fish"
```

Review the [Windows](install.ps1) or [Unix](install.sh) installer before running it. The launcher lives in `$HOME/.moi/bin`. Set `MOI_SDK` before installing to change the default toolchain directory, `$HOME/.moi/sdk`. Rerun the same command to upgrade or [pin an SDK version](docs/projects.md#pin-a-project-to-an-sdk).

| Build host | Desktop target | What to have ready |
| --- | --- | --- |
| Windows x64 | `windows` | Visual Studio 2022 with **Desktop development with C++** and the Windows SDK for native builds. Fresh installs can use the prebuilt Chez toolchain. |
| Linux x64 | [`linux` preview](docs/linux.md) | A C compiler, Make, curl, tar, unzip, zlib development files and libcrypto.so.3. See the [desktop dependencies](docs/linux.md) before building. |
| Intel or Apple silicon Mac | [`macos` preview](docs/macos.md) | Xcode command line tools, CMake and Ninja. Some Android tools may require Rosetta on Apple silicon. |

All three hosts can build Android ARM64 and x86-64 apps. Desktop builds use the host OS and architecture. Check the [capability matrix](docs/capabilities.md) and each package’s targets before choosing a service.

## Create a project

```sh
moi doctor --host-only
moi new Counter --name "Tap Counter" --id com.example.counter
moi check Counter
moi test Counter
```

Open `Counter/main.moi` and `Counter/app/model.moi` in [VS Code or Zed](docs/editors.md). The [starter](tools/starter/) includes a view, an update function and a headless test. The SDK supplies the native host and packaging project.

Each new project includes [`AGENTS.md`](tools/starter/AGENTS.md) so coding assistants can follow an interaction from the view to the model and its tests. Customize it with your own conventions. Run `moi docs` for the installed SDK’s guides, `moi docs language` for syntax or `moi docs views` for UI examples. [Existing projects](docs/projects.md#coding-assistants) can use the same guidance.

| Run on | Command |
| --- | --- |
| Windows | `moi run Counter --target windows` |
| Linux | `moi run Counter --target linux` |
| macOS | `moi run Counter --target macos` |
| Android phone | `moi run Counter --target arm64-v8a --serial DEVICE_ID` |
| Android emulator | `moi run Counter --target x86_64 --serial EMULATOR_ID` |

For Android, enable USB debugging and authorize the host or start an emulator. Use `moi setup --target arm64-v8a` to prepare a phone build and `moi doctor` to find the serial. `moi build Counter` defaults to an ARM64 APK. The [project guide](docs/projects.md) explains the manifest, output paths and cleanup.

## A counter in moi

This [complete single-file app](examples/minimal.moi) keeps the model as one number. The button sends `(increment)` and the next view displays the new count.

```scheme
(import
  moi/ui
  moi/view)

(defevent update [count event]
  (on (increment)
    => (+ count 1))
  (else => count))

(defview view [count]
  (view/inset :page 20
    (ui/column (options (gap :md))
      (ui/spacer)
      (ui/text (format "Count  ~a" count))
      (ui/button "Add one" (on-click '(increment)))
      (ui/spacer))))

(view/run 0 update view)
```

Save the snippet as `Count.moi` and run `moi check Count.moi`. The two spacers get distinct [automatic keys](docs/views.md#keep-identity-stable) at compile time. For a list that can change order, use `(ui/each [task tasks] (key task.id) (ui/text task.title))` so identity follows each task.

In a `.moi` import, `moi/ui` supplies the `ui/` prefix. A library can use a readable alias such as `moi-sound:sound`. See the [application language](docs/language.md) for models, field access and destructuring.

### Work with records and messages

[Tasks](examples/tasks/) uses one declaration for data and state. A bare field is required and a pair supplies a default. Read each handler from top to bottom. `on` names the event, `when` checks an optional condition and `=>` starts the result.

```scheme
(defstruct Task id title [done? #f])
(def first-task (Task-new [id 1] [title "Read a book"]))

(defevent update-task [task event]
  (on (toggle id)
    when (= id task.id)
    => (Task-update task [done? (not task.done?)]))
  (else => task))

(defn caption [{Task title done?}]
  (if done? (string-append "✓ " title) title))
```

See [records and matching](docs/language.md#immutable-records) and the [0.55 migration guide](docs/language.md#upgrading-from-055) before migrating existing declarations.

### Update one part of a view

Keep durable app state in the model. For a value with a small set of readers, [signals and computed values](docs/reactive.md) can update just the relevant subtree. In the [signal counter](examples/signals.moi), `defsignal` owns the count, `defcomputed` derives the caption and `defmemo` tracks the button’s reads.

## Test functions and views

New projects include [a model test](tools/starter/tests/model.moi). Run `moi test Counter` or narrow the run with `moi test Counter --filter counter`. A single file can test a function and the screen that uses it.

```scheme
(import
  (open moi/test)
  moi/test/screen
  moi/view/tree
  (open app/model))

(test "Increment from a tap"
  (def page (screen/mount (tree/button :add "Add" '(increment)) 240 60))
  (expect (update initial (screen/tap! page :add)) => 1))
```

See [testing an app](docs/testing.md#testing-an-app) for table-driven cases, fixtures, error checks and rendering updated state.

## Edit a running app

Run `moi dev Counter --target windows`, replacing `windows` with your desktop target. For a phone, use `moi dev Counter --serial DEVICE_ID`. Leave the watcher running.

1. Tap **Add one** twice.
2. Change **Add one** to **Add ten** in `Counter/main.moi` and `(+ count 1)` to `(+ count 10)` in `Counter/app/model.moi`. Save both files.
3. The count stays at **2**. Tap **Add ten** to reach **12**. [Update the test](docs/development.md#try-a-live-edit) if you keep the edit.

To [try just one function](docs/development.md#try-one-function), leave the change unsaved and open **Code Actions** inside `update` in VS Code or Zed. Choose **moi: Try update in running app**. Undo it without resetting the count, or save the file to keep it. The REPL offers the same workflow with `,replace` and `,undo`.

### Step through a bug

Run `moi history --target windows --record 60` in another terminal. Tap the button twice, then run `moi history --target windows --back`. The running app shows the model after the first tap. Use `--resume` to return to the latest state or `--branch` to continue from the earlier one. [See how to exclude private fields and handle pending work](docs/development.md#inspect-and-rewind-state).

### Tune a transition

In a running project with a transition, open `moi repl --target windows` and type `,motion`. Select a track, scrub to a particular time and try a different spring. [Tune Daybreak’s calendar](docs/motion.md#tune-a-running-animation) and copy the result into your view. VS Code and Zed offer playback controls in **Code Actions**.

### Find the code behind a control

Run these commands from a second terminal, using the same target. Click the button after starting the picker. Substitute `code` for `zed` to open VS Code.

```sh
moi inspect --target windows --pick --editor zed
moi inspect --target windows --output frames.html
moi repl --target windows
```

[Trace a rebuild](docs/development.md#trace-a-rebuild) in the report or [pick a repeated task in Daybreak](examples/daybreak#inspect-a-task). A native dependency change requires a fresh host build. See [live development](docs/development.md) for what survives a reload.

## Packages

Packages can also [teach the editors new forms](docs/extensions.md). Try `forms/validate-fields` in [Daybreak](examples/daybreak/day/model.moi) or `channels/select` in [Relay](examples/relay/tests/count.moi). Restore pins with `moi deps .` to enable hover, completion, formatting and diagnostics.

Use the SDK’s [catalog snapshot](registry/registry-v1.json) or browse [the live directory](https://moi-meta.github.io/moi-registry/). For example, add short sound effects to the counter.

```sh
moi search sound
moi info moi-sound
moi add moi-sound --project Counter
```

Import `moi-sound:sound` and [load a WAV asset](docs/libraries.md#short-sound-effects). Commit `moi.json` with its source URLs, versions, targets and hashes. Use `moi deps Counter` to restore packages after cloning. See [package management](docs/libraries.md) and [writing a plugin](docs/plugins.md).

For Android, add [billing and banner packages](docs/libraries.md#android-purchases-and-banners) to the flavors that use them. Each store and ad network has its own package, sample project and release history.

## Build a release

Choose **one** command for the desired artifact. Set the app’s `version` and `versionCode` in `moi.json` first.

| Output | Command |
| --- | --- |
| Android APK | `moi build Counter --target arm64-v8a --release` |
| Android App Bundle | `moi package Counter --format aab` |
| Windows ZIP | `moi build Counter --target windows --release` |
| Linux tarball | `moi build Counter --target linux --release` |
| macOS app in a ZIP | `moi build Counter --target macos --release` |

The CLI prints the path under `build/release/<id>/`. Configure [Android signing](docs/distribution.md#signing) for an installable release. Mac apps use local ad-hoc signing. See [distribution](docs/distribution.md) for platform requirements. Preview cleanup with `moi clean --dry-run`. [`moi clean`](docs/projects.md#clean-build-outputs) preserves release packages.

The [latest release](https://github.com/moi-meta/moi/releases/latest) includes the SDK, editor extensions, package catalog and signed checksums. [Example sources](examples/) ship with the SDK. Prebuilt apps are optional. [Version 0.60.0](https://github.com/moi-meta/moi/releases/tag/v0.60.0) includes the six platform collections and standalone robot demos.

## Examples

| App | What to explore |
| --- | --- |
| [Daybreak](examples/daybreak) | Animated task list, theme switching, persistence and optional sound effects |
| [Sona](examples/sona) | Music, video, queues, subtitles and Android media controls |
| [Folio](examples/folio) | SQLite notebooks, search and right-to-left layouts |
| [Relay](examples/relay) | Supervised workers, bounded channels and cancellation |
| [Palette](examples/palette) | A reusable UI package backed by a native color library |
| [All examples](examples/README.md) | Smaller demos for text, gestures, cameras, lists, theming and desktop windows |

## Guides

Start with the [documentation index](docs/README.md) or follow a path below.

- **Build a screen** · [Named properties](docs/views.md) · [UI tree](docs/ui.md) · [Controls](docs/controls.md) · [Layout](docs/layout.md) · [Motion](docs/motion.md)
- **Connect state and services** · [Events and effects](docs/runtime.md) · [Background work](docs/async.md) · [Native services](docs/services.md) · [Platform support](docs/capabilities.md)
- **Work on the SDK** · [Architecture](docs/architecture.md) · [Toolchain](docs/toolchain.md) · [Testing](docs/testing.md) · [Roadmap](PLAN.md)

## Verification

Run `moi test Counter` for the project. From the SDK checkout, run `.\moi.cmd test` on Windows or `./moi test` on Unix. Use `test --suite list` on the same launcher to discover [integration suites](docs/testing.md#integration-runner). [Release measurements](docs/performance.md) identify their devices and build profiles.

## License

The moi framework, documentation and original example code are available under the [MIT License](LICENSE). Application builds include the framework license in `NOTICES.txt`.

Third-party code, fonts and other assets retain their own licenses. See the [package directory](https://github.com/moi-meta/moi-registry/blob/main/PACKAGES.md#distribution-and-terms) for the notices shipped with separately versioned packages.

## Versioning

moi follows [Semantic Versioning 2.0.0](https://semver.org/spec/v2.0.0.html), starting with `0.1.0`. Git tags use a `v` prefix, as in `v0.71.0`.

- **Before 1.0.0**, compatible fixes increment the patch number. Features, deprecations and breaking changes increment the minor number and reset the patch to zero. The [release notes](CHANGELOG.md) identify breaking changes.
- **From 1.0.0**, incompatible changes require a major release, compatible features and deprecations require a minor release, and compatible fixes require a patch release.

The public API covers the documented CLI commands, project settings, [runtime behavior](docs/runtime.md) and [Scheme procedures and macros](docs/runtime.md#public-libraries). Libraries under `(moi private …)` are internal. See the [roadmap](PLAN.md) for milestone status.
