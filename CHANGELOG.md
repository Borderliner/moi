# Release notes

## 0.71.0 · Package-defined forms

- [Teach the editors your package’s forms](https://github.com/moi-meta/moi/blob/v0.71.0/docs/extensions.md) with an optional `moi-editor.json` alongside your Scheme library. Scope, clause and row rules work in VS Code and Zed 0.44.0, `moi fmt` and `moi lint`. The editor reads verified source and data without executing package macros.
- Restore pins with `moi deps .`. All 17 active packages now carry their own help. These releases require SDK 0.71.0. Earlier archives keep their original hashes and help.
- Use `moi-forms@0.3.0` to validate ordered fields or `moi-channels@0.1.1` for scoped jobs and receive clauses. Daybreak and the Report test app share the field syntax.

## 0.70.0 · Tune animations in the running app

- Enter `,motion` in a development REPL to [inspect and tune a transition](https://github.com/moi-meta/moi/blob/v0.70.0/docs/motion.md#tune-a-running-animation). Select a layout axis or named channel by component and key or by node ID. See its value, target, velocity and curve.
- Pause, step, scrub, replay and retarget a track. Try a spring or tween, print the curve with `,motion copy` or reset the preview. Reduced motion takes precedence. Scripts can use `moi motion --json`.
- VS Code and Zed 0.43.0 add inspection and playback Code Actions in `defview` and `defmemo`.

## 0.69.0 · Inspect and rewind application state

- Start [model history](https://github.com/moi-meta/moi/blob/v0.69.0/docs/development.md#inspect-and-rewind-state) with `moi history --target windows --record 60` in a running development session. See event tags and changed fields, or use `--json` for scripts. Recording is off by default. Use `--exclude password,token` to omit sensitive top-level fields.
- Step back and forward in the running app. Resume with the live model and its timers, or branch from a snapshot and discard later work. Rewind never replays effects and cannot undo external writes.
- Use `,history` and `,rewind ID` in the REPL. VS Code and Zed 0.42.0 expose recording and navigation through Code Actions in a `defevent`.

## 0.68.0 · Live function replacement

- [Try one function](https://github.com/moi-meta/moi/blob/v0.68.0/docs/development.md#try-one-function) in a running `moi dev` app. In VS Code or Zed 0.41.0, open **Code Actions** inside an unsaved definition and choose **moi: Try … in running app**.
- In `moi repl`, use `,replace FILE` followed by a definition. Review temporary changes with `,edits`, undo the latest with `,undo` or write pending changes in the most recently edited file with `,save`.
- Changes recompile project callers and switch between frames. Compatible state, focus, scrolling and timers survive. Failed compilation or view validation leaves the previous code running. The `start` event runs only at startup or restart. Keep one-time effects out of library initializers, which run again.

## 0.67.0 · Automatic UI identity

- Repeat static controls and simple views in `ui/row` and `ui/column` without writing keys. The compiler assigns private constants by child kind and occurrence. [See how keys work](https://github.com/moi-meta/moi/blob/v0.67.0/docs/views.md#keep-identity-stable).
- Keep explicit keys for moving controls and test selectors. If code looked up a previously unnamed button by `:button`, add `(key :button)` to it. `ui/each` still requires a persistent item key.
- The live inspector identifies automatic keys. VS Code and Zed 0.40.0 explain when to supply keys. The starter and counter examples use the shorter syntax.

## 0.66.0 · Persistent Android optimization settings

- Configure Android release builds in [`moi.json`](https://github.com/moi-meta/moi/blob/v0.66.0/docs/distribution.md#shrinking-and-crash-reports) with the optional `androidOptimization` object. Existing projects keep all four optimizations enabled. Debug, live and desktop builds are unchanged.
- Set `obfuscate`, `optimize` or `shrinkResources` to `false` individually. Set `minify` to `false` to disable the whole R8 pipeline and produce a separate `-unshrunk` artifact.
- Flavors and release profiles inherit settings field by field. `--no-shrink` overrides the effective settings for one invocation. The CLI rejects unknown fields and non-boolean values.

## 0.65.0 · Android release size

- Android release APKs and app bundles now run R8 and shrink unused resources by default. Debug and live builds are unchanged. Use [`--no-shrink`](https://github.com/moi-meta/moi/blob/v0.65.0/docs/distribution.md#shrinking-and-crash-reports) for a separate diagnostic build.
- Archive the matching `-apk-mapping.txt` or `-aab-mapping.txt` alongside native symbols for each release. The app bundle also carries its own R8 mapping.
- moi preserves JNI callbacks, selected plugin bridges and their Android resources. AAR consumer rules still apply. Plugins can declare specific [`keepClasses` and `optionalClasses`](https://github.com/moi-meta/moi/blob/v0.65.0/docs/libraries.md#android-plugin-fields) when required.
- Before building an Adivery app, upgrade the plugin to [moi-adivery 0.2.0](https://github.com/moi-meta/moi-adivery/releases/tag/v0.2.0) for its optional MBridge declarations. Existing Maven locks can stay in place when the dependency graph is unchanged.

## 0.64.0 · Runtime correctness and scaling

- [Shutdown writes](https://github.com/moi-meta/moi/blob/v0.64.0/docs/async.md#finishing-a-write-on-exit) retain independent results. Waiting for one key preserves failures from other keys and leaves unrelated queued work alone. All subscriptions get a cleanup attempt, even if one raises an exception.
- A busy dispatch queue shares available space among subscriptions and workers. A single free slot favors a completed job’s result over its progress update.
- Controlled text fields restore the accepted value, selection and undo history when a reducer rejects an edit. Responsive grids handle fractional sizes even when gaps consume the entire width or height.
- Large layouts reuse key indexes and wide computed values index distinct inputs during evaluation. A [release regression suite](https://github.com/moi-meta/moi/blob/v0.64.0/docs/testing.md) checks growth and verifies the focused editor on the next paint.
- VS Code and Zed 0.39.0 use the updated hover help. The example check reports every missing export together. [Sona 0.9.3](https://github.com/moi-meta/moi/tree/v0.64.0/examples/sona) includes the video frame, fullscreen controls, dialog motion and glass corner fixes in source.

## 0.63.0 · Build isolation and runtime stability

- Release builds use separate staging directories per application. Concurrent writers to the same destination wait their turn. The CLI checks the compiled program before publishing and replaces each finished artifact atomically.
- The [event loop](https://github.com/moi-meta/moi/blob/v0.63.0/docs/runtime.md) stops draining subscriptions while suspended. Dispatch returns false when its 1,024 pending slots are full. Producers should bound their own buffers.
- [Folio](https://github.com/moi-meta/moi/tree/v0.63.0/examples/folio) uses [async/flush](https://github.com/moi-meta/moi/blob/v0.63.0/docs/async.md) to finish a final write during an orderly shutdown. VS Code and Zed 0.38.0 include help for the new effect.
- Native plugins can request a redraw from a worker thread. [moi-mpv 3.1.1](https://github.com/moi-meta/moi-mpv/releases/tag/v3.1.1) uses this to wake the renderer when video frames arrive. Existing polling callbacks remain supported.
- [Sona 0.9.1](https://github.com/moi-meta/moi/tree/v0.63.0/examples/sona) plays a shuffled queue without replacement and stops at the end when repeat is off.
- Registering an upgraded Windows app removes obsolete associations it owns. An older Linux installation can no longer unregister the active copy.

## 0.62.0 · File handling, screen tests and Sona

- Declare [file types](https://github.com/moi-meta/moi/blob/v0.62.0/docs/projects.md#open-files-from-the-operating-system) in `moi.json` and handle `open-file` at launch or after resume. Windows and Linux registration is opt-in. Android and macOS packages declare supported documents.
- [Sona 0.9.0](https://github.com/moi-meta/moi/tree/v0.62.0/examples/sona) opens local media, switches fullscreen on a center double tap and seeks ten seconds on the sides. The toolbar responds on the first tap. Playback, search focus and modal handling use the shared framework APIs.
- [Test offset screens](https://github.com/moi-meta/moi/blob/v0.62.0/docs/testing.md#testing-an-app), input focus, roles and accessible names. New packages include starter tests. Palette and Tally now include host tests.
- Read app and SDK versions from `moi/build`. VS Code and Zed 0.37.0 include updated help and flag retired application imports with their replacements.
- The [registry](https://moi-meta.github.io/moi-registry/) adds Swatches 4.0.0 and Markdown 0.1.0-preview.2. Their view imports require moi 0.38.0 or later. Existing pinned releases remain available.

## 0.61.0 · Unified testing and package cleanup

- Test a function and its view in the same file with [moi/test and moi/test/screen](https://github.com/moi-meta/moi/blob/v0.61.0/docs/testing.md#testing-an-app). Use named cases, table rows, assertions and fixtures without installing a package. Run a subset with `moi test . --filter name`.
- New projects, example tests and SDK suites use the toolkit. VS Code and Zed 0.36.0 highlight the test forms and support hover help and navigation in test bodies.
- **Breaking package changes.** Remove `moi-test` and replace `mpv`, `swatches` and `spectrum` with their `moi-` names. The CLI no longer accepts `sdk:` package sources. See the [migration guide](https://github.com/moi-meta/moi/blob/v0.61.0/docs/libraries.md) before upgrading. The [registry](https://moi-meta.github.io/moi-registry/) now groups versions on each package’s page.

## 0.60.1 · Android package compatibility

- SDK downloads now include the framework source, Windows toolchain, editor packages, catalog and signed checksums. Example apps and the robot demo are built and published on explicit request. Run `moi test --with-examples` to include the example suites.
- Install [Google Play Billing](https://github.com/moi-meta/moi-google-billing/tree/v0.1.2), [AdMob with UMP](https://github.com/moi-meta/moi-google-ads/tree/v0.1.1), [Myket Billing](https://github.com/moi-meta/moi-myket-billing/tree/v0.1.2) and [Tapsell](https://github.com/moi-meta/moi-tapsell/tree/v0.1.1) independently from the [bundled catalog](https://github.com/moi-meta/moi/blob/v0.60.1/docs/libraries.md#android-purchases-and-banners). These versions keep the direct SDKs and let Gradle resolve their transitive dependencies. After updating package pins, regenerate and review the affected Android locks.
- Gradle resolves transitive version conflicts when writing and verifying Android locks. Direct package SDK versions remain exact. Explicit overrides still work. Review both classpaths and their SHA-256 digests before accepting a new lock.
- Android builds now accept duplicate references to a Maven artifact when the file name, versioned coordinate and SHA-256 match. Different bytes for the same key still fail. This fixes release builds that resolve an AndroidX AAR both explicitly and through its default variant.

## 0.60.0 · Distribution flavors and Android view providers

- Select a [distribution flavor](https://github.com/moi-meta/moi/blob/v0.60.0/docs/distribution.md#distribution-flavors) across package commands, builds, runs and tests. The base app remains available without a flavor. `moi/build` exposes the selected name and public settings.
- Android plugins can declare [pinned Maven dependencies and manifest contributions](https://github.com/moi-meta/moi/blob/v0.60.0/docs/libraries.md#android-plugin-fields). Review graph and SHA-256 locks before packaging. The CLI checks ELF alignment in APKs and bundles.
- Embed experimental [Android views](https://github.com/moi-meta/moi/blob/v0.60.0/docs/native-views.md) inline or in a measured bottom dock. Java providers use activity-scoped channels. Existing plugin ABI 2 remains unchanged. Responsive UI now follows Android density changes while running.
- Follow the [two-provider example](https://github.com/moi-meta/moi/blob/v0.60.0/tests/fixtures/distributions/README.md) to build separate Android editions and a provider-free desktop app. The shared editor service supports distribution pins and hover help for the new APIs.

## 0.59.1 · Desktop title bars

- Use [`window/titlebar!` and `window/minimum-size!`](https://github.com/moi-meta/moi/blob/v0.59.1/docs/windows.md#drawing-a-desktop-title-bar) to draw a draggable desktop header and keep its controls reachable. The system handles dragging and resizing. Apps keep the system frame by default. Android and unsupported backends return `#f`.
- [Sona 0.8.1](https://github.com/moi-meta/moi/tree/v0.59.1/examples/sona) combines the track title and player actions in one row. Drag the logo, track name or empty space to move the window. Windows and Linux show custom window buttons with both rounded ends visible. macOS keeps its native buttons. Fullscreen video hides the header.
- Both editors show signatures and examples for the new window APIs when using this SDK.

Existing apps need no source changes. This patch includes two opt-in APIs as an exception to the usual minor-release policy.

## 0.59.0 · Scrolling, adaptive lists and controls

This release combines the 0.57.0, 0.58.0 and 0.59.0 roadmap milestones. There are no separate 0.57.0 or 0.58.0 releases.

- [Scroll indicators](https://github.com/moi-meta/moi/blob/v0.59.0/docs/ui.md) overlay the content. Move the pointer near the edge or scroll to reveal them. They fade away without moving the content. Use `view/content-padding` to keep the last control clear of system UI and `canvas/insets` to distinguish the keyboard, system bars, cutouts and gesture regions.
- [Folio](https://github.com/moi-meta/moi/tree/v0.59.0/examples/folio) wraps note previews using `view/estimated-height`. Lazy columns can now measure rows as they appear and preserve the visible item during reflow. The renderer reuses more shaped labels within the same pixel budget.
- Put icons and actions inside a field with `leading` and `trailing` in `ui/field` or `view/field-content`. The built-in search control keeps the editor focused when you tap Clear. If you inspect its tree, the field now uses the search control’s own key.
- [Dialogs, drawers and sheets](https://github.com/moi-meta/moi/blob/v0.59.0/docs/navigation.md) fade the backdrop in place, reverse without jumping and restore focus after exit. All three support opting out of outside dismissal. Page motion settles consistently at fractional display scales.
- **Display behavior change.** Apps now allow normal screen sleep by default. Use [`system/keep-awake!`](https://github.com/moi-meta/moi/blob/v0.59.0/docs/system.md) for a foreground activity such as reading. Call `moi/request-quit!` to exit through the normal stop handler.

## 0.56.1 · Dialogs, emoji and Android redraws

- In Sona, tap or click outside a menu to close it. Taps on its heading or padding keep it open. Sona’s `dialog-layer` accepts `#f` as its third argument to disable outside dismissal.
- [Dialogs](https://github.com/moi-meta/moi/blob/v0.56.1/docs/navigation.md) dismiss on outside taps by default. Pass `#f` as the fifth argument to `navigation-ui/dialog` or `controls/dialog` to keep the dialog open while retaining Back and Escape.
- Editor and other apps preserve the colors of emoji alongside tinted text when the system has a matching color font.
- Android repaints an idle window when it returns from the background. You no longer need to touch the screen to see it again.
- Folio keeps each page inside its bounds while opening a note or going back. Library and Search switch in place without moving the note cards across the screen. Use [`view/clip-children`](https://github.com/moi-meta/moi/blob/v0.56.1/docs/motion.md) to constrain painting and pointer hits to a container during transitions.

Rebuild existing apps with 0.56.1 to pick up the runtime fixes. No source migration is needed. This patch includes the two compatible UI additions above as an exception to the usual minor-release policy.

## 0.56.0 · Readable events and matching

- **Breaking syntax change.** Write `(on (toggle id) when (= id task.id) => result)` in `defevent` and finish with `(else => fallback)`. Omit the guard when every matching message should run. The Scheme `event-case` API stays compatible.
- Use `[pattern when test => result]` and `[else => fallback]` in `match`. A tagged list such as `(:ok value)` matches the same messages as `(list :ok value)`. A result may contain multiple expressions and return effects.
- Preview a 0.55 project with `moi migrate MyApp --from-055`. Add `--output MyApp56` to create a copy, then run `moi fmt MyApp56`. The [migration guide](https://github.com/moi-meta/moi/blob/v0.56.0/docs/language.md#upgrading-from-055) also covers 0.54 projects.
- The formatter separates event patterns, guards and results. VS Code and Zed 0.35.0 highlight the new syntax. The language server offers contextual help, completions and navigation to payload bindings.
- All examples and starter projects use the new syntax. See [Folio](https://github.com/moi-meta/moi/tree/v0.56.0/examples/folio) and [Sona](https://github.com/moi-meta/moi/tree/v0.56.0/examples/sona) for examples of matching navigation and playback messages.

## 0.55.0 · Records and pattern matching

- **Application syntax change.** Use `(defstruct Task id title [done? #f])` for both data and state. Create values with `Task-new`, copy with `Task-update` and keep positional construction for complete rows. The old two-field form now means a single field with a default. Preview the conversion with `moi migrate MyApp --from-054` before updating. See the [migration guide](https://github.com/moi-meta/moi/blob/v0.55.0/docs/language.md#upgrading-from-054).
- Extract fields with `{Task id title}` in application bindings and views. Use `match` and `defevent` for ordered literal, record, list and vector patterns, `_` discards and `:when` guards. Unknown messages reach the final `else`.
- Build control callbacks with `state/event-fn` and limit numeric values with `layout/clamp`. Explore the new syntax in Tasks, Characters, Daybreak, Folio and Sona.
- VS Code and Zed 0.34.0 recognize brace patterns. The SDK supplies formatting, navigation, diagnostics and generated constructor help. Integration failures include the expression and observed values. Host tests check foreign declarations for conflicting signatures.

## 0.54.0 · Downloadable examples

- Download all 18 examples together for Windows x64, Linux x64, Apple silicon, Intel Macs, Android ARM64 or Android x86-64. The release page opens with a download guide. Each collection includes launch instructions and the apps run without installing the SDK.
- Try Sona on macOS with a bundled libmpv 0.41.0, Core Audio and local media metadata. Daybreak, Folio and Palette now build on all six targets. The registry adds nine package versions and retains existing pins.
- Mac plugins can request AVFoundation, CoreMedia and ImageIO and bundle architecture-checked dynamic libraries. Mac builds use local ad-hoc signing. Linux and macOS remain preview targets.
- New applications and packages include project-specific `AGENTS.md` guidance. Use `moi docs` for offline help.

## 0.53.0 · Low-latency sound effects

- Install [moi-sound 0.1.0](https://github.com/moi-meta/moi-sound/releases/tag/v0.1.0) with `moi add moi-sound`. Preload WAV clips, mix overlapping voices, change pitch, pan, loop, fade or mute a group. The optional SDL3 plugin releases idle audio devices. No media player is required.
- Try **Organize → Completion sound** in [Daybreak](https://github.com/moi-meta/moi/tree/v0.53.0/examples/daybreak). Sound defaults to off. Existing task lists load automatically and the app remembers your choice.
- The [package catalog](https://moi-meta.github.io/moi-registry/) now uses [moi-mpv 3.0.0](https://github.com/moi-meta/moi-mpv), [moi-spectrum 2.0.0](https://github.com/moi-meta/moi-spectrum) and [moi-swatches 3.0.0](https://github.com/moi-meta/moi-swatches). Sona, Palette and editor help use the new names. Existing pins remain valid. See the [migration guide](https://github.com/moi-meta/moi/blob/v0.53.0/docs/libraries.md#migrating-media-projects).

## 0.52.0 · Structured concurrency and messaging

- Fixed a Windows cache race when concurrent builds fetched the same archive. The second download verifies and reuses the first result.
- [moi-channels](https://github.com/moi-meta/moi-channels) 0.1.0 adds bounded and rendezvous channels, timed selection, supervised Chez tasks, pipelines and topic subscriptions. Install with `moi add moi-channels@0.1.0`.
- Added `async/watch` for event sources. Idle listeners occupy no worker slots. Producers wake the app, which drains bounded batches and detaches subscriptions on cancellation, replacement and exit.
- Added the [Relay example](https://github.com/moi-meta/moi/tree/v0.52.0/examples/relay), editor help, and a [release probe](https://github.com/moi-meta/moi/blob/v0.52.0/docs/plugins.md#testing-a-package-before-publication) that builds a disposable app from a package ZIP.

## 0.51.0 · Platform hosts and independent packages

- Separated Android, Windows, Linux and macOS [build hosts and adapters](platforms/) from the shared native runtime. The CLI still builds from the app manifest. Custom Gradle scripts should open `platforms/android/` and `moi clean` recognizes old and new intermediates.
- Removed the last three bundled package copies. Find packages, usage guides and contribution instructions in [moi-registry](https://github.com/moi-meta/moi-registry). The SDK includes a catalog snapshot for offline discovery.
- Existing `sdk:` locks for mpv, swatches and spectrum 1.0.0 work unchanged. The first restore needs the original release ZIP or a cached copy. The CLI verifies both the archive and the original source index before use.

## 0.50.0 · Cross-platform conformance and SDK stabilization

- Fixed an Android race that could lose the link that reopened a paused app. Menu and share callbacks now use bounded queues with a dedicated wakeup path.
- Centralized native device cleanup, renderer changes and module registration. Background playback stays active while cameras, gamepads and sensors are released.
- Shared Android JNI reference and exception handling across system services, networking, documents, windows and media sessions. The media service class is resolved once per host lifetime.
- Added [release checks](docs/capabilities.md#conformance-checks) against all 39 capabilities, including optional module isolation and compressed package limits.
- Added the Tally workload, archive sizes and direct `--budget` checks to `moi test --suite workloads`. Windows CI measures [launch, memory, frame time and size](docs/performance.md#automated-release-checks).
- Public Scheme exports and the native plugin ABI are unchanged. No migration or new deprecations.

## 0.49.0 · Notifications, sharing and desktop integration

- [moi/media-session](docs/media-session.md) adds opt-in Android media controls, audio focus and background playback events without bundling a decoder.
- [Local notifications](docs/integration.md) expose permission checks and cancellation independently of media playback.
- `moi/share` opens system text sharing on Android, Windows and macOS. Apps can also offer an email draft on all four targets.
- `moi/menus` adds desktop menu bars, pointer menus and optional tray actions. See the [platform matrix](docs/capabilities.md) for availability.
- Desktop windows can receive file and text drops. Sona appends dropped media files to its queue.
- [Clipboard](docs/services.md#clipboard-and-controllers) operations exchange HTML fragments with a plain-text fallback on all four targets.
- [Sona 0.7.0](examples/sona) keeps music playing with the screen locked and handles system transport controls using its existing queue. Video still pauses on leaving the app.
- GPU projects fall back to SDL's default renderer on Android emulators to avoid a Vulkan initialization crash.

## 0.48.0 · Networking parity and system integration

- [HTTP and WebSockets](docs/async.md#http-and-https) now use URLSession on macOS. The same loopback tests exercise all four platforms, including cancellation, response limits, redirects and untrusted certificates.
- [moi/system](docs/system.md) exposes appearance, accessibility and locale preferences, opt-in change events and browser handoff. Standard glass surfaces turn opaque when the user requests stronger contrast or less transparency.
- [moi/permissions](docs/system.md#request-camera-access) checks or requests camera access on Android and macOS. Apps can handle the result through a callback or an effect. Windows and Linux check access when opening the device.

## 0.47.0 · Windows, displays and documents

- Use [moi/window and moi/display](docs/windows.md) to manage the main window, paint secondary desktop windows, inspect monitor geometry and react to display changes. Android supports fullscreen and orientation requests on its activity window.
- [moi/documents](docs/documents.md) opens system dialogs and reads or writes selected files without a media dependency. Android apps can keep and release provider grants.
- Try [Tally](examples/tally) for a standalone document and preview example. [Sona 0.6.2](examples/sona) now uses the same dialogs to open media and subtitles, choose library folders and exchange playlists.

## 0.46.0 · Native providers and media packages

- Native plugins can publish and consume named, versioned function tables through [ABI 2](docs/plugins.md#versioned-providers). ABI 1 descriptors and the existing header names remain supported.
- [moi-playback](https://github.com/moi-meta/moi-playback) and [moi-metadata](https://github.com/moi-meta/moi-metadata) 0.1.0 ship independently. The [migration guide](docs/libraries.md#migrating-media-projects) covers the original combined import and offline builds.
- Sona 0.6.1 uses both packages with [mpv 2.2.0](https://github.com/moi-meta/moi-mpv/releases/tag/v2.2.0). Both editors retain hover documentation for the split libraries.
- Public headers live in `native/include/`. Plugin builds no longer inherit the private native source tree. The CLI adapts the original SDK mpv 1.0.0 pin without changing its digest.

## 0.45.0 · Native architecture and capability contracts

- Separate shared runtime and rendering code, platform adapters, optional native services and the plugin host. Existing Scheme imports and ABI 1 plugin headers keep their public paths.
- Query the [platform matrix](docs/capabilities.md) with `moi/system`. Check for a linked implementation before showing a feature and inspect another target without importing its native services. The same catalog guides native module selection on desktop.

## 0.44.0 · Integration tests in Chez Scheme

- Run individual integration checks with [`moi test --suite NAME`](docs/testing.md#integration-runner). Use `--suite list` to discover the suites in your checkout.
- Run the same tests locally and on CI with isolated fixtures, process timeouts and diagnostics. The default `moi test` and project test commands are unchanged.
- Chez now drives Windows accessibility, Android lifecycle and permission tests, native desktop releases, editor checks, package fixtures and performance analysis. The network fixture uses a local .NET peer.
- Windows SDK upgrades install the matching process adapter alongside the previous version. Fresh installations create the launcher in `$HOME/.moi/bin`.
- Android REPL results retain empty strings and whitespace.

## 0.43.0 · One Chez Scheme toolchain

- Use the same [CLI](docs/toolchain.md) for projects, packages, tests, builds, cleanup and live development across Windows, Linux and macOS. Installed SDKs run `moi`. Checkouts use `.\moi.cmd` on Windows and `./moi` on Unix.
- Install without PowerShell on Linux and macOS or Bash on Windows. The Windows prebuild includes the process adapter, both Android cross-compilers and a warm framework cache.
- Launch the language server from [VS Code or Zed](docs/editors.md) 0.33.0. Hover documentation now covers more public APIs, including canvas regions and placement.
- SDK pins for the new toolchain start at 0.43.0. Use the corresponding source checkout for older versions. Existing Windows `moi.ps1` invocations still work.

## 0.42.0 · Trace a running UI element to its source

- [Pick a control](docs/development.md#pick-a-control) with a click or tap to open its call site in Zed or VS Code. Inspect the owning component, key path and chain of macro and constructor locations. Empty layout slots no longer intercept picks.
- Jump to the surrounding call, shared definition or painter with `moi inspect --site call|definition|painter`. Add `--editor code` or `--editor zed` to open the selected location.
- Mark parts of a custom drawing with [canvas/region](docs/canvas.md#inspect-a-drawing). Try the [task title and category chip in Daybreak](examples/daybreak/README.md#inspect-a-task). Standalone builds omit the inspector and region metadata.
- Both Android ABIs use version name 0.42.0 and version code 46. Standard and legacy demo APKs retain their respective signing certificates. The Mac demos use local ad-hoc signatures without Developer ID or notarization.

## 0.41.0 · macOS desktop preview

- Build the same Scheme project on Apple silicon and Intel Macs with `moi build Counter --target macos --release`. The [macOS guide](docs/macos.md) covers setup, native builds and testing.
- Cocoa windows support Retina scaling, text input and Command shortcuts. Core Text renders system and packaged fonts. AppKit exposes control labels, focus, values and actions to accessibility clients.
- SDL GPU supports Metal filters, glass, shadows and [project shaders](docs/canvas.md#project-shaders). Rendering falls back when a GPU device is unavailable.
- [Native plugins](docs/plugins.md) can declare `macos-arm64` and `macos-x64` with C or Objective-C sources. Networking, playback providers and packages without Mac targets remain unavailable in this preview.
- The Mac demos use local ad-hoc signatures. They have no Developer ID signature or notarization. Gatekeeper can block downloaded copies. Build from verified source on a Mac for local testing.
- Both Android ABIs use version name 0.41.0 and version code 45. Standard and legacy demo APKs retain their respective signing certificates.

## 0.40.0 · Linux desktop preview, reactive declarations and build cleanup

- The [Linux x64 preview](docs/linux.md) builds native Chez and SDL3 applications with live development, AT-SPI and native packages. Ubuntu and WSLg tests cover X11 and Wayland. Hardware performance, screen readers, input methods and scaling on a native desktop still need verification.
- [Reactive declarations](docs/reactive.md) add `defsignal`, `defcomputed`, `defmemo` and tracked `@name` reads. [VS Code and Zed clients 0.32.0](docs/editors.md) highlight the new forms. Follow imports to their source and hover over native services, Scheme procedures and package functions for help.
- Preview disk usage with [`moi clean --dry-run`](docs/projects.md#clean-build-outputs). Run `moi clean` to remove build intermediates, or add `--cache` to clear compiled objects too. The SDK keeps up to 16 recent linked programs per profile when idle. Workloads and packaging tools clean up their own temporary builds.
- Sona reuses the Library backdrop and prepares its controls before opening. On a Galaxy A34, [Library opening p95](docs/performance.md#sona-052-on-the-galaxy-a34) fell from 49.26 to 14.91 ms in the Sona 0.5.2 release tests.
- Sona 0.6.0 adds Linux desktop support. The [mpv 2.1.0 plugin](https://github.com/moi-meta/moi-mpv/releases/tag/v2.1.0) uses mpv 0.41.0 across Windows, Linux and both Android ABIs. [HTTP and WebSockets](docs/async.md) use libsoup 3 on Linux.
- Both Android ABIs use version name 0.40.0 and version code 44. The standard and legacy demo APKs retain their respective signing certificates for upgrades.

## 0.39.0 · Windows and Android performance

- On a Galaxy A34, Sona went from 32.5 to 55.3 FPS scrolling 432 titles over paused video. Queue scrolling reached 54.6 FPS. Opening the library still has a slow third frame and its p95 rose from 40.91 to 49.26 ms. See the [five-run comparison and traces](docs/performance.md#sona-over-paused-video).
- Use `(canvas/backdrop color key draw)` with an immutable key to [reuse a static background](docs/canvas.md#backdrop-blur-glass-and-shadows). SDL GPU batches panel state changes and can reuse a large blur as glass moves. The two-argument form still draws every time.
- Android avoids a redundant window resize wait and limits code page permission changes when loading Chez. Compared with 0.38.0, median [launch to first present](docs/performance.md#launch-and-frame-times) fell from 735 to 555 ms for Sona and from 1,673 to 645 ms for Daybreak with OpenGL ES on the A34. Windows releases use preprocessed Chez boot images.
- Passive apps can wait up to 500 ms between idle polls. Input, timers and Android deep links can wake the loop sooner. The [unplugged trial](docs/performance.md#idle-energy-on-battery) measured about 80% fewer wait calls.
- Builds reuse the stripped Petite runtime, verified Windows archives and Android Gradle configuration. Windows live reload reached the running painter in 438 ms, down from 536 ms. [Edit builds](docs/build-speed.md#windows-and-android-build-times) improved on both targets. Unchanged Android builds were slightly slower.
- The standard and legacy demo APKs retain their respective signing keys. Both ABIs use version name 0.39.0 and version code 43. The VS Code and Zed clients remain at 0.31.1.

## 0.38.0 · Readable imports

- [Short imports](docs/language.md#imports) in `.moi` files give `moi/canvas` the namespace `canvas/`. Use `moi-forms:forms` for an alias, `(only app/model update)` for selected names or `(open app/model)` for direct access to every export.
- Import `moi/ui` for named controls and `moi/view` for the view tree and app loop. Existing `(moi container)` and `(moi container tree)` imports still work.
- Run `moi migrate MyApp` to preview updated imports. Use `--output MyAppUpdated` to write a separate copy. The starter and all examples now use descriptive namespaces.
- VS Code and Zed clients 0.31.1 [highlight moi declarations](docs/editors.md#highlighting-moi-declarations) with distinct keywords and function names. Parameters in square brackets share the same identifier styling.
- Android version code advances to 42. The standard and legacy APKs retain their respective signing keys for upgrades.

## 0.37.0 · Independent package releases

- [Spectrum 1.0.1](https://github.com/moi-meta/moi-spectrum/releases/tag/v1.0.1), [Swatches 2.0.0](https://github.com/moi-meta/moi-swatches/releases/tag/v2.0.0) and [mpv 2.0.0](https://github.com/moi-meta/moi-mpv/releases/tag/v2.0.0) now ship from their own repositories. The [catalog](https://github.com/moi-meta/moi/blob/v0.50.0/packages/README.md) lists the new releases alongside the original 1.0.0 SDK snapshots.
- Existing pins keep their original sources and checksums. Run `moi update` to upgrade compatible registry dependencies together, including early SDK pins. Cache packages and the native runtime for each target before rebuilding offline.
- Palette 0.1.1 uses standalone Spectrum and Swatches. Sona 0.5.1 uses the public playback provider API through mpv 2.0.0. The sample media stays in the test fixtures.
- The migration tool converts the old pair of UI imports to `(moi ui)` with `ui/` and `(moi container)` with `container/`. It preserves the current pair.
- Android version code advances to 41. The standard and legacy APKs use their respective demo signing keys. The VS Code and Zed clients remain at 0.31.0.

## 0.36.0 · Native plugin capabilities and module isolation

- Camera and controller support now follow application imports. Apps without these features omit the native modules, and clipboard access stays available independently.
- Native plugins can declare Windows C++17 sources, Android Java sources and resources, and supported system libraries per target. The SDK validates the manifest and files before staging them.
- Playback plugins can use the public `moi_playback.h` header for commands, state and host callbacks. Existing ABI 1 descriptors and bindings remain compatible.
- Android version code advances to 40. The standard and legacy APKs use their respective demo signing keys. The VS Code and Zed clients remain at 0.31.0.

## 0.35.0 · Declarative UI and panel lifetimes

- **Breaking change.** Import `(moi ui)` as `ui/` for controls with named properties. The positional constructors, layout and application loop now live in `(moi container)`, imported as `container/`. See the [migration example](docs/views.md) and [starter](tools/starter/main.moi). The SDK includes updated editor help, definitions and live previews.
- [Paint controls locally](docs/ui.md#drawing-a-control-in-local-coordinates) with `container/paint-local`, place them with `container/at` and read `interaction` and `root-animation`. Canvas text fitting respects grapheme boundaries. Windows and Android can measure long labels without allocating their bitmaps.
- [Presence](docs/motion.md#sliding-a-panel) releases focus and capture on dismissal. The outgoing child unmounts when its slide settles. Sona and Daybreak now use this behavior instead of cleanup timers.
- Lazy lists carry momentum between flicks. Sliders can send preview events during a drag and commit once on release. [Sona](examples/sona) uses that distinction for seeking and adds a persistent music index, a pinnable Library and Queue, folder selection, album covers and light and dark themes.
- Android version code advances to 39. The standard and legacy APKs use their respective demo signing keys. The VS Code and Zed clients remain at 0.31.0.

## 0.34.0 · Optional packages and discovery

- Search the [package explorer](https://moi-meta.github.io/moi-registry/) for nine releases. GitHub Pages serves a static index and package authors publish their own ZIPs on GitHub Releases. The SDK includes a snapshot. Choose the [live registry](https://moi-meta.github.io/moi-registry/registry-v1.json) with `--registry` or `MOI_REGISTRY`.
- Install `moi-icons`, `moi-forms`, `moi-i18n` and `moi-test` at 0.1.0. Sona uses reusable SVG masks, Daybreak validates titles and tests taps, and Folio can switch between English and Persian. The [package guide](https://github.com/moi-meta/moi/blob/v0.50.0/packages/README.md) covers the experimental charts and Markdown packages at 0.1.0-preview.1. Request previews by exact version.
- [Package assets](docs/libraries.md#package-assets) include fonts, images, audio and data. Only imported package namespaces contribute assets to app bundles. Use `moi add moi-test --dev` for test-only dependencies. Run `moi update` to upgrade eligible registry pins together. Cached builds need no running registry.
- [Publish from a signed tag](docs/plugins.md#signed-github-releases) with the GitHub release helper. It checks the remote tag and the uploaded files before publishing. The registry checks archive digests, identities and compatibility.
- Android version code advances to 38. Use the standard APK for new installs or the matching legacy APK for upgrades from the older demo certificate. Both are release builds with demo keys. The VS Code and Zed clients remain at 0.31.0.

## 0.33.0 · SDK installation and build speed

- The [one-line installers](README.md#installation) prepare host tools first. Fresh Windows x64 installations verify a prebuilt Chez compiler, both Android cross-compilers and common release libraries. Linux and macOS compile Chez from source. Platform tools download on first use. Run `moi setup` to provision everything ahead of time.
- [Pin an SDK](docs/projects.md#pin-a-project-to-an-sdk) with a `.moi-version` file. Set `MOI_VERSION` to select a stable release during installation. Set `MOI_FROM_SOURCE=1` for a fresh source build.
- [Incremental builds](docs/projects.md#incremental-builds) reuse verified Chez objects, compile independent import groups in parallel and reuse linked boot images for unchanged inputs. Windows can skip Visual Studio initialization when Ninja confirms the native build is current. See the [release measurements](docs/build-speed.md) for timings and limitations.
- VS Code and Zed now show signatures, return values, examples and documentation for moi APIs and core Chez forms. The existing 0.31.0 extensions work with the updated language server. The formatter puts imports on separate lines and groups up to five exports per line.
- Use PowerShell for the [Windows smoke test and Android emulator helper](docs/testing.md). The Scheme planner reads imports without evaluating application code.
- Android version code advances to 37. Use the standard APK for new installs and the matching legacy APK for upgrades from the older demo signing key.

## 0.32.0 · Visual development tools

- [Pick a control](docs/development.md#pick-a-control) in a running Windows or Android app with `moi inspect --pick --editor zed` or `--editor code`. The selection gesture outlines the element and opens its definition without activating it. The 0.31.0 editor extensions remain compatible.
- Export a [local frame report](docs/development.md#trace-a-rebuild) with `moi inspect --output frames.html`. Follow reactive inputs and readers, see which model fields changed and compare frame costs. Search the element tree for bounds, constraints and source locations. Snapshots can include labels and local paths. The numeric [profile](docs/profile.md) adds update time and keeps names out.
- [Preview a view](docs/development.md#preview-a-component) in a separate tree with sample data, dimensions, themes and temporary property edits. Use `moi preview --reset` to return to the app. Preview expressions run with application privileges.
- [Slow down UI motion](docs/development.md#slow-down-motion) with `moi inspect --speed 0.25`. Timers and media keep their normal speed. The inspector, previews and development compiler stay out of ordinary builds.
- Android version code advances to 36. Choose the standard APK for new installs. Use the matching legacy APK for upgrades from the older signing key.

## 0.31.0 · Editor support and diagnostics

- Install the [VS Code extension](https://github.com/moi-meta/moi/releases/download/v0.31.0/moi-language-0.31.0.vsix) or extract the [Zed development extension](https://github.com/moi-meta/moi/releases/download/v0.31.0/moi-zed-0.31.0.zip). The [editor guide](docs/editors.md) walks through installation and a round trip from a moi view to its Scheme implementation.
- Both clients use [`moi lsp`](docs/language.md#language-server) for completion, go-to-definition, references, docstrings, signature help, live diagnostics, SDK macro previews and document formatting. The Chez server follows import prefixes, renames, re-exports and installed packages.
- Type `task.` to complete a known record or model. The server distinguishes a missing field from a receiver whose type is unknown. It also checks field names in imported destructuring patterns.
- Run [`moi fmt` and `moi lint`](docs/language.md#format-and-lint) with `--check` in CI. Editor checks keep project code unevaluated. Run `moi check` for full compilation with application macros.
- Android version code advances to 35. Choose the standard APK for new installs. Use the matching legacy APK for upgrades from the older signing key.

## 0.30.0 · Release performance on real devices

- The [release workloads](docs/performance.md#release-workloads) measure Daybreak, Folio and Sona on Windows and native ARM64 Android. On the Galaxy A34, Daybreak reached its first frame in 1.16 s with SDL GPU and 1.64 s with OpenGL ES. GPU used 78.5 MiB more peak memory. Direct3D 11 started sooner on Windows. SDL GPU remains opt-in.
- Idle apps wake for SDL input and scheduled work. Daybreak’s idle loop fell from about 81 to 10.5 iterations per second on the A34. The phone was charging, so battery savings remain unmeasured.
- Folio allocated 34% less per frame during the A34 search workload. The runtime reuses accessibility snapshots during paint-only animations, bounds text and geometry caches and skips redundant clip changes. Android packages store precompressed Chez boot images directly.
- Startup still exceeds the tentative 500 ms Android and 200 ms Windows goals. Opening Sona’s library over paused video took 34.7 ms per frame at p95 on the A34. The [report](docs/performance.md#0300-results) includes the method, device budgets and remaining bottlenecks.
- The [examples](README.md#examples) now use the unified moi language. [Sona](examples/sona) replaces the separate Mona example. Sona retains its package ID. Mona’s local data stays with its original installation.
- The Windows and Android mascot downloads now use the production compiler path. Android version code advances to 34. Use the standard APK for new installations or the matching `moi-legacy-*.apk` to upgrade an installation signed with the older key.

## 0.29.0 · Declarative UI ergonomics

- Import [`(moi views)`](docs/views.md) to compose cards, layouts and controls with named properties. The expander checks properties and infers keys for unambiguous static children. Use `ui/each` with an item ID for lists that move.
- Use [compact checkboxes, accessible icon buttons, local typography and corner radii](docs/ui.md#compact-controls-and-local-styling). Native text measurement and drawing share the same font weight on Windows and Android.
- Try [Tasks](examples/tasks) to compare shorthand with explicit constructors. The tests compare the expanded expressions, layout, messages and accessibility states, and exercise selection and motion through live edits.
- Android version code advances to 33. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.28.0 · Application workflow and migration

- `moi new Counter` now generates [application modules and a headless test](docs/projects.md). **Generator change** for scripts that edit starter files. Use `main.moi`, `app/model.moi` and `tests/model.moi`. Existing projects keep their Scheme entry points.
- Preview a [migration](docs/language.md#migrate-a-scheme-app) with `moi migrate Counter`. Write a separate copy with `--output CounterMoi`. The converter flags ambiguous cases for review.
- [Hot reload and the application REPL](docs/development.md#repl-and-inspector) share language checks. Use `moi repl --scheme` for the separate framework console.
- [Mona](https://github.com/moi-meta/moi/tree/v0.28.0/examples/mona) now uses application modules and dotted fields. It shares the same optional mpv dependency and playback tests with [Sona](examples/sona).
- Android version code advances to 32. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.27.0 · Unified application language

- Write an application in [`.moi`](docs/language.md) and check it with `moi check main.moi`. Use `ui/button` for a prefixed binding, `task.owner.name` for a field path and `:primary` for a literal symbol.
- The application prelude diagnoses replaced declarations, including handwritten nested forms and renamed imports. Scheme libraries can still implement macros and share values with application modules.
- Build projects with `main.moi` or `main.ss`. `moi test` runs application and Scheme tests. Pass an explicit entry path if both exist.
- Android version code advances to 31. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.26.0 · Record fields and explicit aliases

- Bind `(fields Point [x as start-x] y)` in parameters and local patterns. Nested and rest patterns keep single evaluation. Existing Scheme aliases remain supported.
- Import [`(moi fields)`](docs/syntax.md#patterns-and-branching) to read fields from a record whose type is only known at run time. Reads respect opaque records and track the actual type across library boundaries and reloads.
- Android version code advances to 30. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.25.0 · Package discovery and registries

- Browse the [package directory](https://github.com/moi-meta/moi/tree/v0.25.0/packages), run `moi search color` or inspect `moi info swatches --json`. Search and installation support a target filter and an [independent registry](https://github.com/moi-meta/moi/blob/v0.25.0/packages/CONTRIBUTING.md).
- `moi add swatches` resolves Spectrum automatically. Add an exact version with `moi add swatches@1.0.0`. Commit `moi.json` to preserve the entire graph and digests. Normal builds use the locked versions without querying a registry.
- `moi update name` checks compatibility and updates indirect requirements. Conflicts, cycles or changed release hashes leave the project file untouched. `moi remove name` drops unused indirect pins.
- The release includes the schema 1 index as `registry-v1.json`. The [authoring guide](docs/plugins.md) covers independent package publishing.
- Android version code advances to 29. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.24.0 · Plugin authoring and publication

- Create Scheme, UI or native packages with `moi new name --kind scheme|ui|native`. The [authoring guide](docs/plugins.md) covers the SDL plugin lifecycle, packaging and independent distribution.
- Run `moi publish path` to make a reproducible ZIP and SHA-256 file locally. Install a tagged release using `moi add github:owner/package@version --sha256 HEX` or pin a direct HTTPS link.
- [Palette](examples/palette) combines Spectrum native color conversion with accessible Swatches controls. The release includes the three standalone 1.0.0 package archives alongside the SDK.
- Android version code advances to 28. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.23.0 · Native packages and optional playback

- Add, update and remove [pinned packages](docs/libraries.md) from the CLI. Native plugins declare their SDK range, ABI, permissions, source files and runtime dependencies. Builds verify hashes, select the current target and include notices.
- **Migration for movie apps.** Run `moi add mpv@1.0.0` and change `(moi cinema)` imports to `(mpv)`. Keep `(moi playback)` for the basic player. [Sona](examples/sona) and [Mona](https://github.com/moi-meta/moi/tree/v0.23.0/examples/mona) now use the same separately versioned plugin.
- Live development and regular builds select plugins by import. Unrelated projects skip the codec downloads and binaries.
- Android version code advances to 27. Use the standard mascot demo for a new installation or the matching `moi-legacy-*.apk` for a legacy upgrade.

## 0.22.0 · Opt-in Scheme syntax and Mona

- Import [`(moi syntax)`](docs/syntax.md) to use `def`, `defn`, `fn`, nested patterns and pipelines. `doc` reads documentation from a binding in the REPL. The standard Chez reader and existing imports are unchanged.
- Define immutable records, models, event handlers and keyed views with `defstruct`, `defmodel`, `defevent` and `defview`. Use an explicit `case` for multiple arities and `fields` for lexical field bindings. [Compare the two styles](docs/syntax.md#one-reducer-two-spellings).
- Try [Mona](https://github.com/moi-meta/moi/tree/v0.22.0/examples/mona), a standalone rewrite of [Sona](examples/sona) with its own app ID and preferences. Both players use SDL_GPU and optional libmpv. Open local media or an M3U playlist to get started.
- Android version code advances to 26. Install the standard mascot demo for a new installation or use the matching `moi-legacy-*.apk` to upgrade an existing legacy installation.

## 0.21.0 · Reusable UI and effect helpers

- Use [`extend-effects`](docs/runtime.md#composing-updates) to add timers or commands after a nested update. [`perform-when`](docs/async.md#conditional-work) starts or cancels background work under one key.
- Animate a sheet, dialog or toolbar with [`ui:slide`](docs/motion.md#sliding-a-panel). Reversals start at the current position. Closing removes controls from keyboard focus and accessibility immediately. [`ui:marquee`](docs/motion.md#scrolling-a-title) scrolls overflowing labels and respects reduced motion.
- Try the helpers in [Characters](examples/characters), [Daybreak](examples/daybreak) and [Sona](examples/sona). Characters compares graphemes and code points. Sona plays local music and video, loads cover artwork, reads and writes M3U playlists and supports subtitles and fullscreen keyboard controls.
- Choose [platform playback](docs/services.md#audio-and-video) with `(moi playback)` or add `(moi cinema)` for libmpv. Playback is optional. Restart [live development](docs/development.md) when you first add either import.
- [Canvas](docs/canvas.md) supports RGBA bitmaps and tinted SVGs. Windows presents the requested initial window size before showing the app. Wheel handlers can take the pointer position. Use `androidReleaseExclude` to omit selected project assets from [Android releases](docs/distribution.md).
- Android version code advances to 25. For the mascot demo, use the standard APK for a new installation or the matching `moi-legacy-*.apk` for an existing legacy installation.

## 0.20.0 · Profiling and optimization

- [Profile an application](docs/profile.md) with `moi profile MyApp` or capture a running development session with `moi profile`. Inspect startup, memory, garbage collection, rebuilds and frame timings. JSON traces retain the latest 360 frames and exclude application data.
- [Compare traces](docs/profile.md#comparing-builds) across repeated runs with configurable thresholds. The host test suite checks that the comparison detects sustained regressions.
- Windows now reuses text and bitmap factories across labels. The median draw time for the changing label test fell from 5.36 ms to 0.69 ms in [Windows development runs](docs/profile.md#windows-measurements-for-0200).
- The development host now includes navigation, controls and diagnostics. Folio works with both `moi dev` and `moi profile`.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 24.

## 0.19.0 · Production builds and distribution

- [Project releases](docs/distribution.md) accept `moi build MyApp --release` and `moi package MyApp --format aab` for a single Android ABI. Sign with your own key or build an explicitly unsigned artifact. Set app SemVer and Android version code independently.
- `moi build MyApp --release --target windows` produces a console-free portable ZIP with a configurable executable name. Private Windows symbols and separate Android APK symbols support native diagnostics.
- Release compilation strips inspector, profiling and source annotations. [Local diagnostics](docs/distribution.md#diagnosing-failures) retain one redacted Scheme callback failure across restarts.
- [Package reusable Scheme libraries](docs/libraries.md) and verify pinned local or HTTPS archives with `moi deps MyApp`. Project tests, cross-compilation, hot reload and releases share the same pins.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 23.

## 0.18.0 · Graphics

- [Canvas](docs/canvas.md) draws SVG and timed GIF assets, multi-stop linear, radial and sweep gradients, cropped and fitted images, PNG masks and scoped blend modes. SVG and GIF assets enable selected SDL_image decoders at build time.
- [Glass and shadows](docs/canvas.md#backdrop-blur-glass-and-shadows) use bounded backdrop capture, blur and distance-based shading with SDL GPU. The theme preserves contrast and reduced-transparency settings. Daybreak uses the new shadow on its main action.
- Supply optional project fragment shaders for Vulkan and Direct3D 12. Host tools compile the shader files and a missing variant draws the original image. SDL GPU remains opt-in after [Daybreak comparisons](docs/renderer.md#measurements) on Windows and the Android emulator.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 22.

## 0.17.0 · Components

- [Controls](docs/controls.md) add switches, grouped radio buttons, sliders, dropdowns, search and date and time pickers. Custom painters retain keyboard, pointer and accessibility behavior.
- [Reading log](https://github.com/moi-meta/moi/blob/v0.17.0/examples/reading.ss) combines signals with theme switching, range controls and progress. [Studio](https://github.com/moi-meta/moi/blob/v0.17.0/examples/studio.ss) demonstrates responsive grids, split views, cards, drawers, navigation and undo.
- Sheets can extend behind system bars while keeping controls inside safe bounds. The Android emulator test checks the rendered backdrop as well as native roles.
- Folio uses the new search field, loading placeholders and edge-to-edge sheets. Tooltips, toasts and snackbars are available in `(moi controls)`.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 21.

## 0.16.0 · Fine-grained reactivity

- [Signals and computed values](docs/reactive.md) support tracked reads, equality-based caching, batched updates and subscriptions alongside immutable app models.
- [Keyed memoized components](docs/reactive.md#memoized-ui) and mounted lazy rows can rebuild independently. The 10,000-row test changes one visible and one offscreen item. Only one row builder runs.
- [Live inspection](docs/development.md#repl-and-inspector) reports dependencies, evaluation counts and cumulative build time in `moi inspect` and the REPL via `(ui-graph)`.
- Daybreak and Folio reuse their list descriptions when unrelated state changes.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 20.

## 0.15.0 · Asynchronous work and networking

- [Asynchronous effects](docs/async.md) run work on Chez threads with cancellation, deadlines, progress and ordered queues. Application events still arrive on the SDL thread.
- [HTTP and WebSockets](docs/async.md#http-and-https) use WinHTTP on Windows and OkHttp on Android. Importing the transport adds the Android Internet permission. Plain connections are restricted to loopback. The Scheme JSON library works independently.
- [Folio](examples/folio) now loads notes, checkpoints drafts and saves changes on SQLite workers. Each connection belongs to its worker.
- Narrow code page changes in the Android Chez kernel during thread teardown. The regression test keeps three peers and the owner running as workers exit.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 19.

## 0.14.0 · Navigation

- [Navigation](docs/navigation.md) gives each tab its own screen stack. Preserve drafts and filters with visit state, validate a saved snapshot on restore and route Back or an interactive edge swipe through the model.
- Animate [screen entry and shared elements](docs/motion.md#screen-entry-and-shared-elements). Dialogs and bottom sheets keep the underlying screen mounted while directing input and accessibility to the panel.
- Add an optional `linkScheme` to `moi.json` for Android links. On Windows, pass `--open` to the executable. Both deliver `open-url` events on the application thread.
- Try [Folio](examples/folio), an offline SQLite notebook with folder selection, search and draft recovery.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 18.

## 0.13.0 · Text editing

- [Text areas and fields](docs/ui.md#text-editing) support touch placement, selection handles, a clipboard menu, keyboard shortcuts, undo and redo. Use `ui:input-mode` for password, email and number keyboards and `ui:validation-error` for an accessible error.
- Edit whole graphemes, including combining marks and emoji sequences. `(moi text)` uses Unicode 17 boundaries. Windows and Android supply visual caret positions for mixed-direction text.
- Apply `ui:direction` to mirror rows and alignment. Try the [editor example](https://github.com/moi-meta/moi/blob/v0.13.0/examples/editor.ss) with Persian and Arabic. Scroll views reveal the active field when the keyboard opens.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 17.

## 0.12.0 · Scrolling and virtualized lists

- [Scroll views and lazy columns](docs/ui.md#scrolling-and-virtualized-lists) support drag, fling, elastic edges, reduced motion, wheel input and keyboard traversal. Nested viewports share clipping with hit testing and accessibility.
- Use `ui:scroll-to` or `ui:scroll-by` with a revision to request a position once. The [10,000-row list](https://github.com/moi-meta/moi/blob/v0.12.0/examples/list.ss) builds only visible rows and a two-row buffer on each side.
- [Daybreak](examples/daybreak) now follows the finger, preserves position through the task editor and reveals saved tasks. Existing task files remain compatible.
- The package verifier runs in PowerShell. The Python command remains available for older scripts.
- Choose the standard mascot APK for a new installation. Continue with the matching `moi-legacy-*.apk` if you previously installed the legacy demo.
- Android version code advances to 16.

## 0.11.1 · Windows REPL reliability

- Fixed an intermittent Windows file lock that could end a [live session](docs/development.md#repl-and-inspector) during a series of REPL commands. The app waits for the command file to be available and consumes it before evaluation. The CLI retries reads of a locked reply without sending the command again.
- The regression test holds both exclusive and shared locks, then checks that 25 consecutive state changes run once each and in order.
- For the Android mascot demo, use `moi-arm64-v8a.apk` or `moi-x86_64.apk` for a new install or an upgrade from 0.8.0 through 0.11.0. Choose `moi-legacy-arm64-v8a.apk` or `moi-legacy-x86_64.apk` to upgrade from 0.1.1 through 0.7.0. Both sets run 0.11.1. The legacy APKs use the earlier signing key. Keep using the same variant on future updates.
- Android version code advances to 15.

## 0.11.0 · Native services

- [App-private files](docs/services.md#app-files) support UTF-8, binary data and atomic replacement. [SQLite](docs/services.md#sqlite-databases) adds bound statements, nested transactions, schema migrations and typed records. Run `moi setup` in an existing checkout to install the pinned amalgamation.
- [Camera capture](docs/services.md#camera) supports enumeration, permission handling, upright previews and PNG saves. Android enables the camera permission only for projects that import the module. Backgrounding closes active cameras.
- [Clipboard, gamepads and sensors](docs/services.md#clipboard-and-controllers) include virtual controller tests, hot unplug handling and independent gyroscope and accelerometer readings.
- The [service tests](docs/services.md#verification) cover Windows x64, Android x86_64 and translated ARM64. Physical camera and haptic quality remain hardware checks.
- Android version code advances to 14.

## 0.10.0 · Live developer tools

- [Use the REPL](docs/development.md#repl-and-inspector) to evaluate Scheme, inspect `model`, import project libraries and enqueue events with `dispatch!` in the running development app.
- `moi inspect` shows the element hierarchy, keys, bounds and focus. `(ui-tree)` exposes the same data in Scheme.
- Release checks decode the Windows and Android boot images and compare them with compiler, reload and inspector markers from development builds.
- Android version code advances to 13.

## 0.9.0 · Hot reload

- [Live development](docs/development.md) watches Scheme projects on Windows and Android. Save a view or reducer to update the running app with `moi dev`.
- Compatible saves retain model data and keyed UI state. Syntax errors keep the previous version running. Use `moi restart` for incompatible changes and `moi stop` to exit.
- Development packages have their own output folders and Android app IDs. Regular builds omit the watcher hooks.
- Android version code advances to 12.

## 0.8.0 · SDL GPU

- Choose `gpu`, `default` or `software` with the project [renderer setting](docs/canvas.md#choosing-a-renderer) or `-Renderer`. SDL GPU is opt-in. The [Daybreak benchmarks](docs/renderer.md) cover Windows and an Android emulator. A physical phone comparison is still pending.
- Draw grayscale and inverted images with `c:image-effect`. Hardware shaders and a cached CPU fallback share the canvas API. Lost devices fall back to software.
- The [install commands](README.md#installation) follow main and select the latest stable SDK. New installations use `~/.moi/sdk` and `~/.moi/bin`. To keep an existing SDK directory, set `MOI_SDK` to that directory before installing.
- Android version code advances to 11.

## 0.7.0 · 13 December 2026

### Scheme macros and Daybreak

- [One-line SDK installers](README.md#installation) set up the `moi` command in PowerShell or Bash. Linux x64 and macOS join Windows as Android build hosts.
- [Immutable models and events](docs/runtime.md) add `define-model`, `event-case` and `effects`. Named updates check field names at expansion time. Event patterns bind exact payloads. Guards construct effects in source order.
- [UI composition](docs/ui.md) adds `ui:with`, `ui:for` and `ui:define-component`. Group modifiers, map lists into keyed children and declare components with optional arguments. [`c:with`](docs/canvas.md#scoped-drawing) scopes drawing transforms, clips and opacity.
- [Daybreak](examples/daybreak) demonstrates all seven macros in a daily planner with animated themes, a calendar, keyboard editing and local storage. The mascot demo and generated starter also use the new forms.
- Full-viewport views, safe-area updates, system bar contrast, modal isolation, input-specific focus cues, wheel events, Back and field submission are available to UI apps. `(moi storage)` provides application preference directories.
- Windows text now uses grayscale coverage without extra edge contrast. Unscaled labels align to physical pixels. The texture cache holds 128 entries within its existing 2,097,152-pixel budget.

### Upgrading from 0.6.0

The existing procedures remain available. Prefix UI and canvas imports with `ui:` and `c:` to distinguish their `with` forms. Measure text on the target display because Windows metrics can change slightly with fractional scaling. Daybreak retains the `daybreak-v1` file format.

The Android demo keeps `org.moi.scheme` and advances to version code 10. Daybreak uses `org.moi.daybreak`. Both downloads use Release builds with debugging disabled and the existing development signing key. The Windows ZIPs contain unsigned x64 executables and their required runtime files.

## 0.6.0 · 13 December 2026

### Moi design system

- [`(moi theme)`](docs/themes.md) provides immutable Night, Day and High Contrast presets. Derive custom colors, typography, spacing, radii, surfaces and motion curves. Check token contrast without SDL.
- Apply `ui:themed` to a whole view or a subtree. Switching themes preserves the identities, focus, text composition and pointer capture of surviving controls. `ui:type-style` selects a type role. Layout accepts spacing tokens and motion modifiers accept named curves.
- Wrap content in a solid or glass `ui:surface`. Glass uses an accelerated tint and rim, with opaque fallbacks for software rendering, a disabled transparency preference, High Contrast and inadequate estimated contrast. Backdrop blur remains future work.
- Switch themes above the robot or run the [Theme studio](https://github.com/moi-meta/moi/blob/v0.6.0/examples/themes.ss) to try a custom type scale and shape changes. New projects expose a theme in `main.ss`.

### Upgrading from 0.5.0

No breaking API changes. Existing views default to Night. Built-in controls have refreshed outlines, hover colors and checkbox marks. Custom painters can read `ui:node-theme`. Explicit dimensions, numeric spacing and motion curves remain supported. The Android demo keeps its signing key and package ID `org.moi.scheme` with version code 9.

## 0.5.0 · 13 December 2026

### Motion

- [`(moi motion)`](docs/motion.md) provides immutable scalar tracks, four tween easings and damped springs. Retarget a spring mid-flight to keep its velocity, or supply the velocity from a gesture.
- `ui:transition` animates the position and size of keyed controls. Hit testing, keyboard placement and accessibility follow the visible bounds. `ui:offset` adjusts a destination without moving siblings. `ui:animate` and `ui:animated` expose named values to custom painters.
- `ui:run` advances motion on foreground time, reuses view descriptions between model changes and stops requesting frames at rest. Disabling animations in Windows or Android skips transitions. An application can also opt into reduced motion with `(ui:reduce-motion? #t)`.
- The demo robot hops on tap and follows a drag. Release it to see it spring back. Switch tabs in quick succession to interrupt the moving highlight.

### Upgrading from 0.4.0

No breaking API changes. Existing elements keep their immediate layout behavior until you add a transition. A painter that transforms pixels independently of the layout still owns its own hit geometry. The Android demo retains the package ID `org.moi.scheme` and signing key, with version code 8.

## 0.4.0 · 13 December 2026

### Declarative UI

- [`(moi ui)`](docs/ui.md) adds keyed, composable views, buttons, labels, checkboxes and single-line fields. Your update function still owns the model. Reordering siblings preserves the identity and focus of surviving controls.
- Use touch, mouse, Tab, Shift+Tab, Enter and Space for interaction. Gesture handlers receive taps, long presses, drags and cancellations. Custom painters can replace a control's drawing while keeping its input and semantics.
- Android exposes virtual accessibility nodes. Windows exposes Microsoft Active Accessibility children. Both can request focus and activation. The Android UI accommodates the reported software keyboard area.
- [`(moi ui tree)`](scheme/moi/ui/tree.sls) runs without SDL for headless tests. The generated counter and mascot demo use declarative views. Try the [editable form](https://github.com/moi-meta/moi/blob/v0.4.0/examples/form.ss) with `./moi.ps1 run examples/form.ss -Target windows`.

### Upgrading from 0.3.0

Existing `moi:run`, canvas and layout programs remain supported. To adopt the UI, import `(prefix (moi ui) ui:)`, return an element from the view and use `ui:run`. Buttons activate on release. The original drawing API still reports taps on press. The new directory starter uses application messages for Add one and Reset. Single-file starters keep the canvas example.

Fields provide basic single-line editing and composition. Selection, full grapheme navigation and assistive text editing are future work. The native bridges expose a flat reading order. The Android demo remains `org.moi.scheme` with version code 7, debugging disabled and the existing demo signing key.

## 0.3.0 · 13 December 2026

### Rendering and layout

- [`(moi layout)`](docs/layout.md) adds constrained rows, columns, stacks and alignment. Sibling keys carry identity across reorders. One set of rectangles supports painting, hit testing and interpolation.
- [`(moi canvas)`](docs/canvas.md) adds a density-aware viewport, safe bounds, SDL renderer capability queries, scoped clipping, affine transforms and opacity. Shapes include rounded rectangles, filled polygons and horizontal or vertical gradients.
- Draw and measure Unicode labels with DirectWrite on Windows and StaticLayout on Android. Use the system font or a bundled font. PNGs and labels share a bounded texture cache.
- Directory projects package files under `assets/` on Windows and Android. The demo and generated projects use the responsive canvas.

### Upgrading from 0.2.0

Existing drawing calls and the default 360 × 640 canvas remain available. Opt in with `(c:responsive!)` before `moi:run` after importing `(prefix (moi canvas) c:)`. Check the contents of any existing project `assets/` directory before distribution. The builder will now include those files. Keep the Windows bundle's `content/` folder beside the executable.

The Android demo keeps `org.moi.scheme` and the same development signing key. Version code 6 upgrades version code 5. The download APKs have debugging disabled. These demo builds are for testing, and publishing your own app requires your own signing key.

## 0.2.0 · 13 December 2026

### Core framework

- Chez libraries replace source concatenation. The host links the app and its imported libraries into one boot file. Import `(prefix (moi) moi:)` and, for permissions, `(prefix (moi android) android:)`.
- [The reactive runtime](docs/runtime.md) keeps one model per app. Updates receive lifecycle, input, timer and application events. Effects queue messages. Views redraw when the model changes or SDL needs the frame restored.
- One-shot and recurring timers report elapsed active time and pause in the background. The error hook receives the phase, event and original Scheme condition.
- Android and Windows use separate adapters. The [demo](https://github.com/moi-meta/moi/blob/v0.2.0/examples/hello.ss) and generated counter use the new model API.

### Developer tools

- PowerShell handles setup, project generation, checking, testing, building and launching on Windows. The emulator helper and integration suites still use Python.
- `./moi.ps1 new Counter` generates a project with an editable name, icons and package ID, a standalone model library and a test. Use `./moi.ps1 test Counter` to run it and `./moi.ps1 check Counter` to compile without packaging.

### Compatibility and migration

PowerShell 7 is now required, including for the existing Python CLI wrappers. Use a `.ss`, `.scm` or `.sps` extension with `new` to generate a single file. Other destinations now create directories. Programs compile as lexical Scheme programs. Code relying on implicit top-level rebinding or private framework globals may need changes.

The documented 0.1 callbacks remain available to scripts without imports. New programs use explicit imports. Android keeps `org.moi.scheme` for the demo, increments `versionCode` to 5 and uses the same development signing key for upgrades. Downloadable demos keep debugging disabled.

## 0.1.3 · 13 December 2026

### Android startup and memory

On Android 15 and later, moi skips SDL's duplicate request for windowed mode at startup. This avoids a 500 ms wait when the surface already fills the display and no resize occurs. Fullscreen transitions still go through SDL.

The downloadable demo APKs now run with debugging disabled to reduce startup overhead and memory use. Local development commands still produce debuggable APKs.

### Performance checks

The [performance checks](docs/performance.md) now track time spent before Chez initialization separately and test the regression thresholds. Petite keeps gzip compression after comparisons on an emulator and native ARM64.

### Compatibility

The Scheme API and public commands are unchanged. Android keeps `org.moi.scheme` and advances `versionCode` from 3 to 4. The demo APKs use the same development signing key for in-place upgrades from 0.1.2. Use your own release key for store distribution.

## 0.1.2 · 12 December 2026

### Startup and package size

Normal launches skip the smoke test's forced garbage collection. SDL initializes sensors on the first accelerometer request. The Android build now optimizes the Chez kernel and native bridge. Both platforms compress the Scheme boot files and omit unused source metadata from Petite.

The ARM64 demo APK shrank from 6,046,418 to 5,010,533 bytes and the x86-64 APK from 6,542,364 to 5,297,159 bytes. The [performance checks](docs/performance.md) measure Android launch time, Chez startup, first presentation and process memory separately. Earlier releases lack the first-frame marker.

### Mascot

The demo's pixel robot is now the framework logo and the Android and Windows app icon. SVG, PNG and ICO files are in [assets](assets).

### Compatibility

The documented Scheme procedures and commands are unchanged. Android keeps `org.moi.scheme` and advances `versionCode` from 2 to 3. Use a matching debug signing key to upgrade. On Windows, extract the full bundle together.

## 0.1.1 · 12 December 2026

### Fixed

The Android and Windows loaders now name the affected boot file when startup fails. An empty `petite.boot` or `app.boot` previously produced a generic message that could omit the reason. The loader distinguishes empty files from read failures and reports the first error before attempting to load another file.

### Compatibility

The Scheme API and public commands are unchanged. There are no breaking changes. Android keeps the application ID `org.moi.scheme` and advances `versionCode` from 1 to 2. Install the matching debug APK over 0.1.0 using the same signing key. On Windows, extract the full bundle so the executable, DLLs and boot files stay together.

## 0.1.0 · 12 December 2026

Initial development release for Android ARM64, Android x86-64 and Windows x64, using Chez Scheme and SDL3.
