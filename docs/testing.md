# Testing moi

`moi test` runs the [motion inspector regressions](../tests/motion-lab.ss). They load Daybreak’s calendar curve declarations into a headless panel, reverse a spring, compare a copied curve on an independent tree, and verify reduced motion, channel isolation, invalid arguments and unmount cleanup. The `live --application` suite also exercises track selection, scrubbing, curve export and both editors’ shared commands through a running app.

`moi test` covers [development history](development.md#inspect-and-rewind-state), including a headless edit with Folio’s model and a temporary asynchronous file writer. It checks exclusion, copy isolation, bounds, stale selections, one write across rewind and cancellation of old worker results. The live application suite runs the CLI, REPL and editor actions against the same app, verifies the displayed values and checks timer suspension, resumption and cancellation on a branch.

Run `moi test` for automatic UI identity regressions, including a 2,048-child group. Run `moi test --suite identity` for the [host benchmark](performance.md#automatic-ui-keys). Use `moi test --suite live --target windows --application` to check inspector metadata and node reuse across reloads.

Use `moi test --suite list` to see the suites in your checkout. For a documentation change, compile complete samples with `moi check path/to/main.moi --target windows` on Windows or substitute the local desktop target. When a sample imports packages, use a project with those pins and run `moi deps` first. The [example directory](../examples/README.md) lists runnable projects and their model tests.

For an app you created, run `moi test Counter` from the directory containing `Counter/`. The [project guide](projects.md#check-test-and-run) explains how the CLI discovers tests.

For the framework, follow [Building from source](projects.md#building-from-source). Run `./moi test` on Linux or macOS and `.\moi.cmd test` on Windows. Integration suites use the same commands on each supported host. The Windows installer test needs PowerShell 7 to run the installer. Run builds and integration suites one at a time. Several tests replace the generated files for their target.

For [release performance checks](performance.md#release-workloads), use Tally, Daybreak, Folio and Sona. The Windows CI job checks Tally against [software rendering limits](performance.md#automated-release-checks) and exercises the analysis against synthetic traces. The [conformance probes](capabilities.md#conformance-checks) check the platform matrix, release size and optional module isolation.

Workloads and build-speed tests keep logs, traces and measurements in `build/workloads` and `build/speed`. Their temporary SDKs, projects and compiled files go in a separate `build/scratch` directory for each run. Packaging, native service probes and release isolation checks also discard their temporary files on success or failure. After a process interruption, use [`moi clean --dry-run`](projects.md#clean-build-outputs) to check for leftovers. The Windows installer suite creates a disposable SDK. The Unix bootstrap test needs a separate SDK directory.

Run `moi test --suite package-assets --target windows` and repeat with `arm64-v8a` or `x86_64` to check namespaced assets, binary fidelity, decoder inclusion, rejected paths and unused pins in release artifacts.

Run `moi test --suite ecosystem` on Windows to install five independent packages, run a component test, build all three release targets without an index, inspect packaged SVGs and notices and launch the Windows ZIP. Use `--registry https://moi-meta.github.io/moi-registry/registry-v1.json` for the live directory or `--source path/to/zips` for the same five local ZIPs. The [test project](../tests/ecosystem) includes both preview packages.

## Testing an app

The SDK includes `moi/test` for assertions and `moi/test/screen` for headless views. No package install is required. Put a file such as `tests/counter.moi` in your project. You can exercise functions and interactions in the same file.

```scheme
(import
  (open moi/test)
  moi/test/screen
  moi/view/tree)

(defevent update [count event]
  (on (increment) => (+ count 1))
  (else => count))

(test-each "Increment" [before after]
  [[0 1] [4 5]]
  (expect (update before '(increment)) => after))

(test "Tap to increment"
  (defn counter [n] (tree/button :add (number->string n) '(increment)))
  (def page (screen/mount (counter 0) 320 60))
  (def event (screen/tap! page :add))
  (expect event => '(increment))
  (screen/render! page (counter (update 0 event)) 320 60)
  (expect (screen/text page :add) => "1"))
```

Use `screen/mount-at` and `screen/render-at!` with a `layout/bounds` rectangle to exercise an offset viewport. For example, `(screen/mount-at form (layout/bounds 429 0 360 640))` places a pane beside a sidebar. Use `screen/focused?`, `screen/role` and `screen/accessible-name` with the tree and a unique key. All three report missing and ambiguous keys. A role or label checks the model of the control. Use `tree/semantics` to also check whether assistive technology can reach it.

See [Daybreak's editor controls](../examples/daybreak/day/editor.moi) and [tests](../examples/daybreak/tests/model.moi) for sharing real actions between a painted app and a headless test. Import `moi/view/tree` for controls you want to test without a native renderer.

Run `moi test .` or `moi test . --filter increment`. The filter matches a case-insensitive substring of a test name including the row number, such as `Increment [2]`. Each file runs in its own Chez process. Imports and top-level setup still run, so put side effects inside named tests. A row’s expressions run only when selected. A failed named test leaves the remaining cases runnable. Failures, unmatched filters and file errors produce a nonzero exit status. Uncaught errors outside tests stop the run.

| Form | Contract |
| --- | --- |
| `(test "name" body ...)` | Use a nonempty name. Local definitions can follow actions. Keep mutable state local to the test. |
| `(test-each "name" [x y] [[1 2] [2 3]] body ...)` | Run an independent body for each row. Every row must match the argument count. |
| `(expect actual => expected)` | Evaluate actual then expected once each and compare with `equal?`. Failures report the source location and both values. |
| `(expect predicate)` | Require a truthy result. Use `(expect (eq? a b))` for identity or `(expect (= a b))` for numeric equality. |
| `(expect-near actual => expected tolerance)` | Absolute error must be at most the finite, nonnegative tolerance. |
| `(expect-raises error? expression)` | Require an exception accepted by the predicate. Other exceptions propagate. |
| `(with-fixture [port (open-input-string "ok") (close-port port)] body ...)` | Bind the resource and run cleanup when the body exits, including on failure. |

Use `screen/node` for unique keys, `screen/send!` for raw input events and `screen/advance!` to advance animations by seconds without sleeping. A tap returns the release message. Apply the reducer and render the next view yourself. `screen/pixel-differences` compares two decoded RGBA8 bytevectors given width, height and channel tolerance (0 through 255). The harness does not capture native windows, decode images or simulate OS services.

Chez scripts can import `(moi test)` and `(prefix (moi test screen) screen/)`. In a standalone script, a failing test raises immediately. Keep these imports in test files so they stay out of app builds.

## Integration runner

Integration suites can use `(same actual expected)` for structural equality or `(expect = actual expected)` for numerical equality. Both evaluate operands once from left to right and include the expression and values on failure.

`moi test` also compares literal foreign procedure declarations in the SDK and tools. Add package sources with `scheme --script tests/foreign.ss ../moi-playback/src ../moi-mpv/src` from the checkout. The check allows bytevector and raw pointer views of the same address. It compares Scheme declarations with one another. Native integration tests still need to exercise the C implementation.

Run `moi test` for the framework or `moi test path/to/app` for a project.
From a checkout, use `./moi` on Unix or `.\moi.cmd` on Windows. Set up the
target toolchain with `moi setup` first.

```text
moi test --suite list
moi test --suite runner
moi test --suite docs
moi test --suite language
moi test --suite build-cache
```

Each suite runs in a fresh Chez process. The runner gives each invocation its
own directory under `build/scratch` and removes it on success or error.
Child processes have a deadline. An unexpected exit reports the command and
captured output. The runner self-test checks quoting, merged output, timeout
and cleanup. The docs suite checks offline guides and SDK selection from
outside the checkout. It applies the example from the generated `AGENTS.md`
to a fresh app and runs its checks. The language suite checks source locations and diagnostics.
The cache suite changes macro dependencies without changing timestamps,
then exercises corrupt cache recovery.

| Command | What it checks |
| --- | --- |
| `moi test --suite lsp` | Real language server requests through the launcher, including diagnostics, hover and navigation. |
| `moi test --suite capabilities` | Build and run the [native capability](capabilities.md) probe with and without database and gamepad imports. Use the host desktop (under Xvfb on headless Linux) or add `--target arm64-v8a` or `--target x86_64` to inspect APKs. Add `--serial emulator-PORT` to sign temporarily and run both Android fixtures on a dedicated SDK emulator. |
| `moi test --suite device-modules --target windows` | Native symbols follow the imported modules after successive release builds. Also accepts Android ABIs. |
| `moi test --suite native-services --service plugin --build-only` | Compile and inspect a native plugin without launching an app. Set `--target x86_64` to check Android Java and resource packaging. |
| `moi test --suite profile-regression` | Compare profiler reports against synthetic inputs. |
| `moi test --suite core-scaling --target windows` | Measure computed and layout growth and reject a controlled edit in a release app. |
| `moi test --suite performance-regression` | Validate startup comparisons and detect missing or inconsistent timestamps. |
| `moi test --suite workload-regression` | Exercise workload reports and budgets with synthetic data. |
| `moi test --suite idle-regression` | Check battery interval calculations and malformed samples. |

The `core-scaling` suite builds a disposable release app. Windows CI uses SDL’s dummy video driver and software rendering. On a dedicated moi Android emulator, run `moi test --suite core-scaling --target x86_64 --serial emulator-5554` with its serial. Without a serial, an Android run checks packaging only.

Each CPU measurement uses the median of seven warmed samples with collection before timing. Increasing distinct inputs from 500 to 4,000 or stack children from 400 to 3,200 must cost at most 24 times the smaller measurement, with a 0.2 ms floor on the limit for fast machines. This leaves room for allocation and scheduling noise while catching a return to quadratic growth. The suite also rejects an edit without changing the model and checks the focused editor on the next paint. These timings exclude presentation and GPU work.

For a release workload, start with `moi test --suite workloads --target windows --app daybreak --runs 1`.
See [performance](performance.md#release-workloads) for comparisons and trace analysis.
Run the [Linux desktop](linux.md) or [Mac desktop](macos.md) suite on the corresponding host.
The Windows accessibility suite uses the system .NET Framework compiler for the MSAA client.
The network suite uses the .NET 8 SDK on PATH or in `$MOI_SDK/dotnet8` for its local HTTPS and WebSocket server.

To add a suite, put a Chez script in `tests/integration/NAME.ss` and use the
helpers in [integration.ss](../tests/integration.ss). Keep fixtures under
`tmp` and exercise commands through `moi` or `bad`. A failing assertion
must exit nonzero. Add the invocation to the relevant platform workflow.

## Distribution and native view checks

Run these commands from the SDK checkout. The first packages local plugins and tests the project and target errors without an Android build. Each Android run resolves dependencies for both providers, checks missing and altered locks, then builds offline. Supply `--offline` to the suite to require a warm cache from the start.

```sh
moi test --suite distributions
moi test --suite distributions --build --target windows
moi test --suite distributions --build --target x86_64
moi test --suite distributions --build --target arm64-v8a
```

The Windows test checks the base ZIP and starts the executable. Android checks public metadata, permissions, queries, DEX classes, resources, assets and library markers in release APKs and bundles. Packaging validates native ELF load alignment on both formats and APK zip alignment. The [manual checks](../tests/fixtures/distributions/README.md#exercise-the-host) cover readiness, geometry, keyboard, navigation modes, disposal and stale callbacks. Host tests in `tests/ui.ss` exercise keyed updates and event rejection without Android.

Add `--serial emulator-5584` to either Android command to sign both fixture APKs with a disposable key and check startup, native view callbacks, Home and resume on a dedicated SDK emulator. Use the serial of a running test AVD that supports the target ABI. The suite removes its temporary apps. See [R8 diagnostics](distribution.md#shrinking-and-crash-reports) when investigating a release-only failure.

The initial runtime checks used Android 15 on the x86-64 16 KiB emulator with a locally signed release build. ARM64 was inspected at package level. The checks do not establish device performance, GPU renderer behavior, API 26–29 keyboard compatibility, TalkBack order or leak freedom for a third-party SDK.

## Host tests

The runtime stress cases cover 100 pause and resume cycles, a 10,000-event burst, 1,000 subscription replacements and ordered final writes on close. They check timeout, failure, late wakeups and cleanup. The native plugin fixture sends 10,000 redraw requests in one burst.

```powershell
.\moi.cmd doctor
.\moi.cmd test
.\moi.cmd test examples/daybreak
```

The first suite checks [Sona’s queue and playback behavior](../examples/sona/tests/queue.moi) and exercises Scheme services, the event loop, macros, layout, motion, themes, UI, the mascot model and performance comparison thresholds. The second checks Daybreak’s model and file recovery. Neither needs a window, an Android device or Python.

### Measuring build speed

Run `moi tools build-speed --target arm64-v8a` from a Git checkout with a prepared SDK. On Windows also run it with `--target windows`. Each run extracts HEAD into a new build directory, generates a counter and measures a first release build, an unchanged build and an edit to the button label. The check verifies boot file reuse and rejects stale output after the edit. Use `--warm-framework` to include a separate preparation step. Signing credentials are cleared for this process.

The script reports milliseconds and bytes in `build/speed/<run>/results.json`. The reload value is the median of three project compilations after an initial warm-up. It excludes change detection, device transfer and drawing. The first build may include platform provisioning or Gradle downloads. For installation timing, use `moi test --suite install` on Windows. Add `--source path/to/moi-sdk-windows-x64.zip` to check a prebuilt SDK, reject corrupt archives, verify warm caches and build the first Windows release. The test uses a local archive of Git HEAD, a temporary user profile and a disposable SDK. On Unix, point `MOI_SDK` at an empty directory and run `sh tests/install.sh` to exercise the piped installer before Chez is available.

The [Stability workflow](../.github/workflows/stability.yml) runs the Windows packaging job on pushes and pull requests. Release branches and manual runs also exercise the installer, Scheme tests and Android builds on Linux and macOS. The Linux job checks activation in Bash, Zsh and Fish. Emulator and physical device checks run separately.

## Windows integration

| Command | Coverage |
| --- | --- |
| `moi test --suite migrate` | Preview a legacy app, create and check a new copy, retain comments and assets, and flag ambiguous conversions. |
| `moi test --suite live --application` | Verify picking and source locations, preview isolation, slow motion, model and signal changes and HTML export. Check reload, REPL isolation, keyed focus, selection and motion through list edits. Try a view from an unsaved editor buffer, replace a reducer and an imported helper, reject broken code, undo and save. Check the process, timer, focus, scroll position and startup count across edits. Add `--target x86_64 --serial emulator-5584` for Android. |
| `moi test --suite access --app sona --background` | Title bar hit testing, window controls, fullscreen, playback, volume, favorites and filtering in Sona. |
| `moi test --suite build-isolation` | Build two generated Windows releases concurrently, compare boot digests and packaged identities against serial builds, then reverse the order and contend for the same destination. |
| `moi test --suite file-handlers` | Exercise upgrades, obsolete type removal and unrelated associations in a disposable Windows registry key. Linux desktop release tests also exercise competing installations. |
| `moi test --suite extensions` | Publish an unknown package locally, reject malformed metadata, run the [authoring guide](extensions.md), and check scoped completion, diagnostics, formatting and expansion in independent clients. |
| `moi test --suite projects` | Generate a project in a path with spaces. Verify overwrite protection, app metadata and assets on Windows and Android. |
| `moi test --suite canvas` | Check clipping, paths, gradients, PNGs, multilingual labels and a local Arial font. |
| `moi test --suite android-release` | Build a new project with and without a temporary key. Check APK and bundle signatures, versions, native symbols, distinct R8 mappings and an unshrunk control build. Toggle `androidOptimization` on the same project and check that disabled passes and restored defaults take effect after cached builds. Pass `--target arm64-v8a` or `--target x86_64` and `--serial emulator-5584` for launch and resume on a compatible SDK emulator. |
| `moi test --suite profile-compare --baseline before --candidate after` | Compare matching [frame traces](profile.md#comparing-builds). The host suite checks this comparison with synthetic regressions. |
| `moi test --suite profile` | Record a timer-driven view, a cached component, a forced collection and phase timings. Also run with `--target x86_64 --serial emulator-5584` or `--target arm64-v8a --serial emulator-5584`. |
| `moi test --suite libraries` | Build and import two pinned source packages, check notices, reject missing requirements, malformed paths and incorrect hashes. Add `--target arm64-v8a` to cross-compile. Run `moi test --suite live --library` for reload coverage. |
| `moi test --suite diagnostics` | Crash a release callback with sensitive fixture data. Check local redaction, recovery after relaunch and removal. |
| `moi test --suite desktop-release` | Inspect the ZIP, executable name, GUI subsystem and symbols and run the extracted release. |
| `moi test --suite themes` | Check three palettes, nested themes and opaque fallbacks. |
| `moi test --suite native-services --service documents` | Check Unicode paths, empty and oversized files, truncation, unavailable providers and Android system picker cancellation on an emulator. |
| `moi test --suite native-services --service windows` | Check monitor metrics, secondary drawing, close isolation, error recovery and Android's single-window behavior. |
| `moi test --suite native-services --service metadata` | Read a directory, tags and cover art on desktop. Check invalid content URIs on Android. Assert that the player is absent. |
| `moi test --suite native-services --service playback` | Prepare a silent two-second color test, play, display, pause, seek, change speed and reach the end. Use `--target x86_64 --serial emulator-5584` or `--target arm64-v8a --serial emulator-5584` for Android. |
| `moi test --suite native-services --service workers` | Run 128 short jobs while the UI thread keeps executing. Add `--target x86_64 --serial emulator-5582` or `--target arm64-v8a --serial emulator-5582` to exercise Android thread teardown. |
| `moi test --suite network` | Run the HTTP client against a loopback server, including JSON, binary data, worker cancellation, timeouts, redirects, size limits, fragmented WebSocket messages, close frames and untrusted HTTPS and WSS certificates. Add `--target x86_64 --serial emulator-5582` or `--target arm64-v8a --serial emulator-5582` for Android. The test removes its ADB reverse mapping on exit. |
| `moi test --suite animation` | Check interrupted slides, keyboard focus, marquee clocks, worker effects and reduced motion. |
| `moi test --suite access` | Exercise keyboard input, focus, state and activation through the Windows accessibility bridge. When the test window cannot take foreground focus, use `--background` to feed the same keys to SDL from a test-only build. Add `--app scroll` to page through 10,000 rows and activate the last item. Use `--app daybreak` to check scrolling, editing and filtering with a temporary 96-task file. Use `--app studio` to select a room and check the drawer, bottom sheet and dialog. Use `--app reading` to change a slider value through MSAA and check switch, radio and progress states. Use `--app folio` to launch a note by URI and verify a background SQLite save. |
| `moi test --suite graphics --renderer gpu` | Check blur boundaries, shadow falloff, glass fallback, project shader variants and uniforms. Sample color stops, SVG, animated GIF, masks, blending and image transformations. Also run with `--renderer software` on Windows and `--target x86_64 --serial emulator-5584` or `--target arm64-v8a --serial emulator-5584` on the dedicated 720 × 1280 emulator. |
| `moi test --suite renderers --require-gpu` | Check GPU image filters, simulated device loss and fallback. Omit `--require-gpu` when testing on a host without a supported driver. |
| `moi test --suite live --target windows` | Test hot reload, REPL evaluation, inspection, error recovery, file locks and restart. |
| `moi test --suite windows` | Unpack the Windows ZIP, capture three software-rendered frames and check starter generation, mocked services and startup failures. |

## Android emulators

The [emulator helper](../tools/cli/emulator.ss) runs on Windows x64 with hardware virtualization. It prepares a dedicated 720 × 1280 Android Virtual Device (AVD) on first use. Choose one profile, start it in a separate terminal and wait for Android to finish booting. Keep it unlocked. Add `--headless` to hide the emulator window.

| Profile | Start command | ADB serial | Execution |
| --- | --- | --- | --- |
| Android 11 · `moi30` | `moi emulator x86_64` | `emulator-5580` | x86-64 |
| Android 11 · `moiarm` | `moi emulator arm64-v8a` | `emulator-5582` | ARM64 through translation |
| Android 15 · `moi16k` | `moi emulator 16k` | `emulator-5584` | x86-64 or translated ARM64, 16 KiB pages |

Android emulators use the default SDL renderer for GPU projects. Vulkan initialization can crash the app on Android 11 or terminate the emulator on the 16 KiB Android 15 image. The release capability test exercises this fallback. Physical devices keep the requested renderer.

Use disposable emulators for these checks. Tests install apps, send input, stop processes and exercise system dialogs. The clipboard test writes and clears text. A translated ARM64 run provides compatibility coverage. Measure phone performance on physical hardware.

### Build the mascot demo

```powershell
.\moi.cmd build --target arm64-v8a
.\moi.cmd build --target x86_64
.\moi.cmd tools verify-apks
```

The Chez APK test checks both signatures, package identity, boot images, ABI and 16 KiB ZIP and ELF alignment. Rebuild the demo after tests that package a different app. The two demo APKs share the same application ID, so install one at a time.

### Launch and lifecycle

Run the group for your active profile in a second terminal. The `android` and `stability` suites install and restart the mascot on a dedicated SDK emulator. They check the ABI and expected page size for the selected profile. Pass `--source path/to/apks` to use archived builds. The launch tests save screenshots and logs in `build/checks/<abi>/`. The stability tests run five cold launches, kill the background process, verify recovery and save reports in `build/stability/`. See the [archived stability results](stability.md) for prior measurements.

```powershell
# Android 11, x86-64
moi test --suite android --serial emulator-5580 --target x86_64
moi test --suite stability --serial emulator-5580 --target x86_64
moi test --suite android-diagnostics --serial emulator-5580
moi test --suite permissions --serial emulator-5580
```

The diagnostics and permission suites use disposable packages and remove them after testing. The diagnostics fixture raises a Scheme exception and checks for one error in its log. The permission fixture requires the English Android 11 image. It exercises interruption, denial, grant and repeat requests for activity recognition without reading activity data.

```powershell
# Android 11, translated ARM64
moi test --suite android --serial emulator-5582 --target arm64-v8a
```

```powershell
# Android 15, 16 KiB pages
moi test --suite stability --serial emulator-5584 --target x86_64
moi test --suite stability --serial emulator-5584 --target arm64-v8a
```

### Interaction and native services

- **Themes.** Start the mascot demo on **Hello** in Night mode. Run `moi test --suite theme-demo --serial emulator-5582` to check all three backgrounds, the tap count and accessible focus.
- **Forms.** Run `moi test --suite ui-android --serial emulator-5582 --expect-keyboard` to test editing, keyboard layout and accessibility. Omit `--expect-keyboard` when Android hides the software keyboard. See [accessibility coverage](ui.md#accessibility).
- **Reading log.** Run `moi test --suite controls --serial emulator-5584` to check Android widget roles, checked states, slider touch and arrow keys. Add `--target arm64-v8a` to exercise translation on the same emulator. With `--studio` the test changes months, checks drawer isolation and Back, chooses a room and checks a temporary sheet screenshot for side gaps.
- **Display policy and quit.** Run `moi test --suite lifecycle --target windows` and `moi test --suite lifecycle --serial emulator-5584`. Check repeated owners and one orderly stop. The emulator also checks the window manager during Home, resume and release of the final owner.
- **Folio.** Use `moi test --suite folio --serial emulator-5584 --target arm64-v8a` to check an idle redraw after Home, open a deep link, edit a draft, force-stop the test app, restore it, move and save a note, restart and search. Omit `--target` to use native x86-64.
- **Editor.** Run `moi test --suite ui-android --serial emulator-5584 --fields` to inspect multiline, email, numeric and password keyboards, validation and password masking on Android 15.
- **Scrolling.** Run `moi test --suite ui-android --serial emulator-5584 --scroll` to swipe a [virtual list](ui.md#scrolling-and-virtualized-lists), check accessible rows, jump to the end and activate the final item.
- **Motion.** Run `moi test --suite animation --serial emulator-5582` for x86-64 or append `--target arm64-v8a` on an ARM64-capable emulator. The compiled test interrupts a slide, checks keyboard activation and dismissal, verifies reduced motion and runs a timer alongside a background worker.
- **Live development.** Run `moi test --suite live --target x86_64 --serial emulator-5580` to test the [watcher, REPL and inspector](development.md). Add `--network` to exercise live HTTP and WebSocket imports and check the permission on the installed app. Add `--cinema` to check the optional libmpv bridge in the live REPL.
- **Native services.** Follow the [service test matrix](services.md#verification) for files, SQLite, cameras and peripherals. The emulator helper disables cameras by default. The camera suite requires a separate configuration with emulated front and rear cameras.

## Editor packages

The host suite runs [formatter and index tests](../tests/editor-tools.ss) and a [protocol integration test](../tests/integration/lsp.ss). See [building the clients](editors.md#building-the-clients) to package a VSIX and Zed development extension, run the VS Code test host and check live diagnostics in Zed.

The hover tests read each public library's export list, including nested libraries and renamed exports. They request help at call sites in both `.moi` and `.sls` buffers and check the signature, description, result and example. When adding an API, document it in [the editor reference](../tools/editor/help.ss) under its defining library. Use `@` in an example for the name at the cursor and `%` for a sibling's prefix. Every module that re-exports the binding must also export those siblings.

Every pin in the offline package registry needs a help entry. The tests inspect bundled libraries and locally cached package sources, including sublibraries. Run `moi deps` for the relevant example before testing an external package on a fresh checkout. The tests never fetch or run package code.

The protocol test checks that opening an unchanged library leaves its importers' diagnostics alone. It then edits a docstring in memory and closes the library without saving. Hover in the importing file must show the edit and then the original text.

### Maven resolution

Run `moi test --suite maven` after Android setup. It builds a temporary file repository, resolves competing transitive versions offline, verifies identical lock output, exercises a legacy override and rejects a substituted direct dependency, changing versions, missing locks, graph changes and modified bytes.

## Release packages

### SDK release

Stage `moi-source.zip`, `moi-sdk-windows-x64.zip`, the VS Code and Zed packages, `registry/registry-v1.json` and `CHANGELOG.md` in a fresh directory. Continue to [prepare release notes and checksums](#prepare-release-notes-and-checksums). The [SDK guide](../tools/cli/sdk-guide.md) lists the downloads. Any leftover app archives or APKs stop the release.

### Build every example

Only run this section on an explicit request for example builds. The Stability, Linux desktop and macOS desktop workflows have an optional **examples** input for manual runs. Use `moi test --with-examples` for the extra host tests or append `--with-examples` to the Linux or macOS integration suite.

Use a clean checkout at the release commit. Keep credentials and the distribution directory outside tracked files. Use the same Android demo keystore across releases. On Windows set `ANDROID_USER_HOME` to the directory containing the established demo `debug.keystore`. The builds use the release profile with a test certificate. Check the certificate against the last release before uploading.

```powershell
.\moi.cmd tools package-examples --target windows --output dist/v0.71.0
.\moi.cmd tools package-examples --target arm64-v8a --output dist/v0.71.0
.\moi.cmd tools package-examples --target x86_64 --output dist/v0.71.0
```

Dispatch **Linux desktop** and **macOS desktop** at the same commit with the `examples` input enabled. Download the three artifacts whose names end in `-examples` after confirming the run commit and result. Put their contents directly into the same distribution directory. To reproduce locally use `./moi tools package-examples --target linux` under a desktop session, or `./moi tools package-examples --target macos` on each Mac architecture. The default destination is `build/distribution`.

The tool builds each top-level `.moi` file and each project containing `moi.json` in `examples/`. Support directories such as `demo/` are excluded. Add `--dry-run` to review the launch paths. Each target produces one full collection plus a standalone mascot. Packaging extracts the result again, compares its files, launches each desktop app through its first frame, checks Mac signatures and verifies the Android package IDs, ABI and signing certificate. A missing dependency or failed app stops packaging. Desktop archives contain ready-to-run folders or app bundles. Android archives contain individual APKs.

### Prepare release notes and checksums

For a regular SDK release, run the following from the tested commit. For an explicitly requested release with apps, stage all six collections, standalone demos and both legacy demo upgrades alongside the SDK files and add `--with-examples` to `release-guide`.

```powershell
.\moi.cmd tools release-guide --source dist/v0.71.0 --output build/release-notes.md
gpg --armor --detach-sign dist/v0.71.0/SHA256SUMS.txt
gpg --verify dist/v0.71.0/SHA256SUMS.txt.asc dist/v0.71.0/SHA256SUMS.txt
```

The command checks the exact file list and versioned notes. With `--with-examples`, it also verifies the [app download table](../tools/cli/release-guide.md), all six inventories and archived READMEs before writing `SHA256SUMS.txt` and the guide. Keep the notes outside the upload directory. Use the generated Markdown as the draft body, compare every uploaded file and SHA-256 digest with the local directory, then publish. Never reuse a released version.

### Check the standalone mascot

The packaging script stages the mascot as a project and runs the same `--release` compiler and native packaging path as other apps. It verifies the local Android demo certificate and compares packaged boot files, notices and mascot artwork with the production outputs.

```powershell
.\moi.cmd tools package-demo
.\moi.cmd tools verify-demo --source build/distribution
```

For the older signing key, use `moi tools verify-apks --source dist/v0.71.0 --legacy` with the two downloaded legacy APKs. Packaging and APK verification require no Python.

Stage the Windows ZIP and both APKs from `build/distribution/`. Other Windows builds can overwrite the convenience copy in `build/`. Pass `--source build/distribution` to `moi test --suite android` or `moi test --suite stability` to run the exact distribution builds. Android may reject a downgrade or an upgrade signed with another key. Use a fresh test AVD for incompatible installations.

To verify a downloaded release, place `moi-windows-x64.zip`, `moi-arm64-v8a.apk` and `moi-x86_64.apk` together in a directory such as `dist/v0.71.0`. Run this from the matching checkout after preparing the two Android targets.

```powershell
moi tools verify-demo --source dist/v0.71.0
```

This check compares the packaged boot images with fresh development builds. It decompresses the records without executing the downloaded Scheme code. On Windows, every probe must also match a development build converted to Chez's native VFASL format. The check verifies that the mascot excludes the reload service, REPL compiler, picker, preview controls, frame tracing, native test fixtures, optional SQLite and media backends, and Android camera permission. Use the [release notes](../CHANGELOG.md) to choose between the two Android signing keys for demo upgrades. The demo keys are for testing. Use your own signing configuration for store distribution.

For performance work, see [Android startup and memory](performance.md) and [Daybreak renderer measurements](renderer.md).

## Packages and plugins

Run `moi test --suite package-cli`, `moi tools test-cli` and `moi test --suite package-author`. The tests cover transactional edits, checksums, target compatibility, archive constraints, scaffolding, stable publication and cached HTTPS sources. Use `moi test --suite native-services --service plugin` to run the native bridge.

For the real [Palette project](../examples/palette), run `moi test --suite access --app palette --background` on Windows. Run `moi test --suite palette --target arm64-v8a --serial emulator-5580` on a dedicated moi emulator, adjusting the serial and ABI as needed. This test publishes the packages into a scratch project, installs and runs that app, selects a color and copies a hex value to the emulator clipboard. It removes its own app afterward.

Run `moi test --suite registry --target windows --build` and repeat with `arm64-v8a` and `x86_64`. The suite installs all SDK catalog releases and creates a second local index with upgrades, invalid entries and deliberate conflicts. It builds a fresh app with registry access disabled before and after updates and removal. Omit `--build` for a compile-only pass.
