# How moi works

A project owns its model, views, effects and assets. The SDK supplies a compiler, a Scheme runtime library and a native host. A [package](libraries.md) can add Scheme code, assets or a native plugin. The host for each operating system is shared by all projects built with that SDK.

A [package-defined form](extensions.md) has two readers. Chez expands the imported macro at compile time. The shared editor server reads the pinned library and its optional `moi-editor.json` as data. The CLI validates the document and caches it with the source by archive digest. Formatting and linting use the same binding index. Applications ship without these editing rules.

## From a tap to a frame

Follow the [starter view](../tools/starter/main.moi) and [model](../tools/starter/app/model.moi) side by side.

1. `view/run` starts the app with `model/initial`, `model/update` and a view function. The [runtime](../native/runtime/main.c) receives SDL and platform events.
2. The [view tree](../scheme/moi/view/tree.sls) routes pointer or keyboard input to the control. The **Add one** button supplies the message `(increment)`.
3. The [Scheme loop](../scheme/moi/private/loop.sls) calls the update function on the application thread. The reducer returns a count one higher. The same reducer runs in a [headless test](../tools/starter/tests/model.moi).
4. The view describes the new screen. The runtime reconciles keyed nodes, resolves layout and paints through [SDL3](../native/rendering/). A stable key lets a row retain its identity when its position changes.

`moi/ui` supplies named properties such as `(on-click …)`. `moi/view` owns the tree operations, runners and lower-level constructors. `moi/controls` builds additional controls on that foundation. They share keys, input routing and semantics. A [custom painter](canvas.md) can draw inside a node while the view still supplies its accessible name and action.

## Choosing where state lives

| State or action | Owner | Example |
| --- | --- | --- |
| Data that should survive a different screen or a restart | Application model and explicit persistence | [Daybreak’s model](../examples/daybreak/day/model.moi) and [storage](../examples/daybreak/day/store.moi) |
| A small changing value and its derived caption | [Signal, computed value and memoized reader](reactive.md) | [Signal counter](../examples/signals.moi) |
| Focus, selection, editing and animation progress | Keyed nodes, component state and motion tracks | [Tasks](../examples/tasks/) |
| Delayed or external work | [Effects](runtime.md#composing-updates) and [workers](async.md) that report events | [Characters](../examples/characters/) |
| Long-lived producers and bounded messaging | [moi-channels](https://github.com/moi-meta/moi-channels) and an app-thread listener | [Relay](../examples/relay/) |

A view can be evaluated more than once. Start a timer, write a file or play a sound from an event or effect. When replacing work, cancel the previous operation and reject stale results. A producer may already have queued a message before it observed cancellation.

The [development history](development.md#inspect-and-rewind-state) stores a bounded copy of the model after each successful reducer call when enabled. The [recorder](../tools/live/moi/private/history.sls) supplies a separate model to the view while the loop suspends event delivery. A branch discards the old queue and timers, cancels workers and invalidates their dispatch callbacks. Ordinary builds compile away the session hooks.

## From source to a release

| Stage | What happens | Source |
| --- | --- | --- |
| Launch | A small launcher finds Chez and the SDK. The CLI resolves user paths from the original working directory. | [Entry](../tools/moi.ss), [dispatcher](../tools/cli/main.ss) |
| Resolve | Validate `moi.json`, the selected target, locked dependency graph and ZIP digests. A release excludes test-only dependencies. | [Project](../tools/cli/project.ss), [resolver](../tools/cli/resolve.ss), [build](../tools/cli/build.ss) |
| Compile | Expand `.moi` forms, load Scheme libraries and compile for the target machine. The program and its Scheme dependencies become `app.boot`. The build records selected native modules in `modules.txt`. | [Language](../tools/language.ss), [compiler](../tools/compile.ss), [cache](../tools/cli/cache.ss) |
| Link | CMake selects the matching platform host, shared rendering code, requested modules and plugins. Android uses Gradle and the NDK. | [Shared CMake](../native/CMakeLists.txt), [modules](../native/modules/build.cmake), [hosts](../platforms/) |
| Package | Bundle the native app, `petite.boot`, `app.boot`, runtime libraries, assets and notices. Release artifacts go under `build/release/<id>/`. | [Desktop](../tools/cli/desktop.ss), [Android](../tools/cli/android.ss), [distribution](distribution.md) |

A desktop build targets the host OS. Android cross-compilation creates a native boot image for one ABI per artifact. A development session also includes [live tooling](../tools/live/) for reload, inspection and evaluation. Release builds use the saved program and omit the live compiler and session.

For [live function replacement](development.md#try-one-function), the watcher keeps temporary source for edited project files. Both editor actions and REPL commands use the same local session. The compiler substitutes those files during dependency resolution and recompiles callers against the cached framework. The running app validates a separate candidate between frames before switching its handlers. Only an explicit save writes temporary definitions to the project.

## Platform and package boundaries

- [`scheme/moi/`](../scheme/moi/) holds public libraries. `private/` contains implementation details. Use [`.moi`](language.md) for apps and ordinary Chez libraries for framework code.
- [`native/`](../native/) contains the shared runtime, rendering, service contracts and plugin manager. [`platforms/`](../platforms/) contains OS adapters and the SDK-managed Android project. Platform SDK downloads live under `MOI_SDK`.
- [`registry/registry-v1.json`](../registry/registry-v1.json) is a snapshot of the [independent catalog](https://github.com/moi-meta/moi-registry). Application pins contain exact versions and digests. A catalog entry alone adds no native code.
- [`moi_plugin.h`](../native/include/moi_plugin.h) defines the public plugin interface. [`moi_playback.h`](../native/include/moi_playback.h) describes the playback provider contract. The [plugin manager](../native/plugins/plugin_manager.c) connects callbacks to the host. See [writing a plugin](plugins.md) before depending on an ABI.

An OS capability, a linked module and an available device are three different checks. For example, an app can link the camera adapter on a supported OS and still receive a permission denial or find no cameras. Consult the [matrix](capabilities.md) and handle the result of the operation.

## Distribution and platform UI

Resolve [one distribution](distribution.md#distribution-flavors) before compiling Scheme. This gives the compiler, tests, editor, assets, native stage and packager one dependency graph. Gradle-only flavors would select too late for boot images or desktop builds. The SDK owns the Gradle project and generates only the selected contributions. A package can request a repository group. The application approves the source and commits its own artifact lock. Neither a lock nor a manifest makes executable plugin code safe.

[Android views](native-views.md) use the existing tree for keys, bounds, clipping and modal state. The SDL thread submits changed geometry and consumes queued events. A separate Android adapter owns child views and callbacks for one activity. This keeps Android classes and lifetimes out of the C ABI. An inline child overlays a rectangle. A dock changes the actual SDL surface allocation so existing navigation and safe-area calculations still work. Texture composition and platform dialogs have different lifetimes and remain separate.

## Host tests

The [project runner](../tools/cli/test.ss) starts a separate Chez process for each test file. [Named cases](../scheme/moi/test.sls) report to that process and the CLI combines their counts. [Screen helpers](../scheme/moi/test/screen.sls) reconcile a real view tree and route synthetic input without opening an SDL window. A test passes the returned event to the model and renders the next view explicitly. Use [target probes](testing.md) for native integration, graphics and platform behavior.

## Diagnose the right layer

Start with `moi check MyApp` for compilation and `moi test MyApp` for model behavior. Check the target declared by each dependency when a project works on one OS only. For a live UI issue, [pick the node](development.md#pick-a-control). For a performance report, reproduce it in a [release build](performance.md) and record the renderer, target, device and workload.
