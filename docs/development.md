# Live development

Start with the [counter project](../README.md#create-a-project). Run the commands from the directory containing `Counter/`. In a source checkout, use `.\moi.cmd` on Windows or `./moi` on Linux and macOS.

## Start a session

Choose a target. Leave `dev` running in one terminal and wait for `Ready. Watching`. Run the inspection commands in a second terminal. For Android, replace the serial with the one listed by `moi doctor` and keep the app in the foreground.

| Target | Start the watcher | Inspect the live UI | Open the REPL |
| --- | --- | --- | --- |
| Windows x64 | `moi dev Counter --target windows` | `moi inspect --target windows` | `moi repl --target windows` |
| Linux x64 | `moi dev Counter --target linux` | `moi inspect --target linux` | `moi repl --target linux` |
| macOS | `moi dev Counter --target macos` | `moi inspect --target macos` | `moi repl --target macos` |
| ARM64 Android | `moi dev Counter --serial DEVICE_ID` | `moi inspect` | `moi repl` |
| x86-64 Android | `moi dev Counter --target x86_64 --serial EMULATOR_ID` | `moi inspect --target x86_64` | `moi repl --target x86_64` |

Run desktop sessions on the matching OS. Restart the watcher after changing package dependencies or native plugins so the host can be rebuilt.

The command launching an Android session needs the device serial. The other commands reach the watcher for that target in the same SDK installation or checkout. Use `moi stop` with the same `--target` to end the session.

## Measure a session

Use `moi profile --target windows` in a second terminal to capture a running session. To start a new timed run, supply the project path. See [profiling](profile.md) for the trace columns and interpretation.

## Try a live edit

1. Tap **Add one** twice. The counter shows **2**.
2. In `Counter/main.moi`, change the caption to **Add ten**. In `Counter/app/model.moi`, change `(+ count 1)` to `(+ count 10)`. Save both files.
3. The label changes and the count stays at **2**. Tap **Add ten**. The count becomes **12**.
4. To keep the edit, change the first expectation in `Counter/tests/model.moi` to `(expect (update initial '(increment)) => 10)` and run `moi test Counter --filter counter`.

The watcher recompiles the entry and its imported project libraries when a `.moi`, `.ss`, `.sls`, `.scm` or `.sps` file changes under the entry directory. It ignores build and hidden directories. Stop and rerun `dev` after changing assets, `moi.json`, native code or the framework. Restart it when you add a native package import. For example, `moi-playback:playback` selects the system player on Windows and Android. Adding `moi-mpv:mpv` selects [libmpv](libraries.md#migrating-media-projects), including on Linux and macOS. The development host caches the Scheme modules, but the project’s imports select the native backends. On Android, adding camera or network imports can also require a new APK to declare permissions.

## Try one function

Start `moi dev Counter --target windows` with a fresh starter project. Tap **Add one** twice. You can try a new reducer without saving the file or resetting the counter.

**From VS Code or Zed**, edit `Counter/app/model.moi` and change `(+ count 1)` to `(+ count 10)`. Leave the file unsaved. Put the cursor in `update` and choose **Code Actions → moi: Try update in running app (windows)**. Only the enclosing definition goes to the watcher. You can also select the entire definition. The editor and watcher must use the same SDK installation.

**From a terminal**, run `moi repl --target windows` in a second window. Enter the first line on its own, then paste the definition.

```scheme
,replace app/model.moi
(defevent update [count event]
  (on (increment) => (+ count 10))
  (on (reset) => 0)
  (else => count))
```

The counter stays at **2**. Tap **Add one** to reach **12**. Use **moi: Undo last live edit** or type `,undo`. The next tap takes you to **13**. Undo restores code and leaves the current model in place.

| REPL command | Effect |
| --- | --- |
| `,replace FILE` | Read one complete definition for the entry file or an imported project library. Paths are relative to the entry file’s directory. Use `,cancel` to discard incomplete input. |
| `,edits` | Show temporary definitions for this target, newest first. The session holds up to 32 edits. |
| `,undo` | Recompile without the newest edit. This leaves files and editor buffers untouched. |
| `,save` | Write all pending changes in the most recently edited file. Check the original bytes first and refuse a stale write. Edits to other files remain temporary. |

For scripts use `moi repl --target windows --replace app/model.moi --expression '…'` with a complete definition, or use `--edits`, `--undo` or `--save`. Ordinary REPL definitions stay in the REPL. Only try code you trust.

Use the same name, definition kind and accepted argument counts. The editor recognizes top-level `defn`, `defevent`, `defview` and `defmemo` forms. The terminal also accepts Scheme procedure definitions such as `(define (bump n) (+ n 10))` in Scheme files. Each definition can contain up to 262,144 characters and the UTF-8 file can occupy up to 4 MiB. For a signature change, edit the definition and callers together on disk.

The watcher recompiles the project, including callers, against the cached framework. A successful replacement or undo switches code between frames, resets scratch REPL bindings and preserves compatible state, timers, focus and scroll position. Keep the same UI keys and roles. Library and program initializers run again. Put one-time effects in `start`, which does not replay. Compilation, migration or view validation errors leave the last accepted code and edit history in place. Errors in later events follow the [runtime error policy](runtime.md).

Save an edited buffer normally to keep all its changes. A successful disk reload, a restart or ending the development session discards **all** temporary edits. Check `,edits` first. Use `,save` for terminal edits on files without unsaved editor changes. For an incompatible model, save the project and [restart](#what-survives-a-save). Native dependencies and assets require a new `moi dev` run.

## Inspect and rewind state

Run `moi dev Counter --target windows`. In a second terminal, start recording, then tap **Add one** twice.

```sh
moi history --target windows --record 60
moi history --target windows
moi history --target windows --back
```

The counter shows **1**. The report marks the selected snapshot with `>`. Each row gives the snapshot ID, the event tag and the top-level fields that changed. A number or other non-record model has one value called `model`. An empty change list means the recorded values stayed equal. The first row is the baseline if it still fits in the history.

| Action | CLI option | REPL command |
| --- | --- | --- |
| Begin a fresh recording, including the current model | `--record 60` | `,record 60` |
| Inspect the timeline and selected model | No option, or `--json` for scripts | `,history` |
| Pause on the latest model | `--pause` | `,pause` |
| Step through recorded events | `--back` or `--forward` | `,back` or `,forward` |
| Display a particular snapshot | `--rewind 3` | `,rewind 3` |
| Continue at the latest live state | `--resume` | `,resume` |
| Continue from the selected snapshot and discard its future | `--branch` | `,branch` |
| Return to live state, erase snapshots and stop recording | `--clear` | `,clear` |

Use the same target as the watcher. In the counter, `--resume` returns to **2**. If you choose `--branch` while viewing **1**, the next tap takes you to **2** on a new path. IDs increase even after a branch. Use IDs from the current session. An evicted ID or a failed view check leaves the previous selection in place. In [VS Code or Zed](editors.md#step-through-events), use Code Actions inside a `defevent`.

### What gets recorded

Recording starts only on request in `moi dev`. The recorder keeps **event tags and detached model snapshots** in memory. It never saves event arguments or a history file. A history report includes a bounded preview of the selected model. Like other development commands, the report crosses the local session mailbox. Treat terminal output, REPL evaluation and screenshots as sensitive.

Exclude top-level record fields **before** recording. For a model with fields `user`, `password` and `token`, run `moi history --target windows --record 60 --exclude password,token` or enter `,record 60 password,token` in the REPL. Each name must match a field exactly. A bad name rejects the request. Excluded slots take their **current live values** when rendering or branching. The history report marks them `<excluded>`. This keeps those slots out of the recording. It cannot hide copies elsewhere, values rendered by your own view or access through the privileged REPL. For nested secrets, exclude the containing top-level field.

Choose 1–256 entries, including the baseline. Independent per-model and total size budgets can evict older entries early. Use acyclic data made of ordinary records without inheritance, pairs, vectors, strings, bytevectors, symbols, characters, booleans and numbers. An unsupported or oversized initial model rejects recording. If a later model cannot be copied, moi stops recording, clears the snapshots and explains why in `moi history`. The app keeps running. Copying is synchronous, so use a short recording with representative data when debugging. Turn recording off for performance measurements.

### What happens to effects

Rewind renders a detached copy. It does **not** call earlier reducers, repeat effects or undo writes, commits or network requests. Recorded worker results are visible through the models they produced. Keep views pure, since validating and painting a snapshot calls view code. Signals, native resources, animation state and text selection live outside the recorded model.

- **Paused** — Ordinary input is ignored, the app clock stops and queued events wait. In-flight workers may finish. Their timeouts still use wall time. The REPL’s `model` refers to the displayed state. Resume or branch before calling `dispatch!`. Keep the app in the foreground for development commands. Closing it still runs shutdown against the live model.
- **Resume** — Restore the live model and its timer deadlines. Retained events and worker results are eligible for delivery again. Background time spent inspecting history produces no catch-up ticks.
- **Branch** — Start with a fresh copy of the selection. Drop later snapshots, queued events and timers. Cancel existing workers cooperatively, dispose subscriptions and reject dispatch from old effects. Already running operations can still have external effects. Native callbacks outside moi’s dispatch mechanism remain the app’s responsibility. Select a stable point before a pending save or after its result. A pending flag in the model does not restart the job.
- **Reload** — A successful reload, function replacement or undo returns to live state and starts a fresh baseline with the same exclusions. Restarting or closing the session clears history and disables recording.

## What survives a save

- Chez loads compiled project code into the running application. Each edit evaluates library and program initializers again. Keep one-time work in the `start` event. Use the model for persistent UI state.
- Reload replaces the update, view and error handlers together. It keeps timers, compatible data and the live UI tree. Keep element keys and roles stable to retain focus, editing and motion state. UI descriptions are checked on a temporary tree before switching. Painters, canvas drawing, effects and callbacks run in the actual app. Runtime errors there still follow the [normal error policy](runtime.md).
- The loader matches the old and new initial models by value kind, vector length, record name, field names and mutability. It reconstructs records with the new descriptors, retaining shared references. Prefer acyclic, plain data. Keep examples of nested record types in the initial model. Cycles, procedures, opaque objects, inherited records, a new entry mode or an unknown record type require a restart.
- A compile error leaves the previous code running. Fix the file and save again. An incompatible edit also leaves the previous model intact. To use the last successfully compiled program with a fresh model, tree and timers, run `moi restart --target windows` in another terminal. Restart sends `stop` to the old program and `start` to the new one. It leaves files on disk intact. Use `moi stop --target windows` to exit. Match the watcher's target for each command.

## REPL and inspector

The entry file selects the default REPL. A `.moi` application uses the
[application prelude](language.md), including dotted fields and the same
checks for handwritten Scheme declarations as a build. A legacy `.ss`
program uses Scheme. In either session, `moi repl --scheme` opens the
low-level Scheme environment for framework work. It has separate imports
and definitions. Both environments see the same running model and event
queue and reset on successful reload or restart.

Try `(defn twice [n] (+ n n)) (twice 21)` in an application REPL.
Use `(import (open app/model))` to bring an application's exported procedures
into scope. A watcher recompiles changes to both `.moi` and Scheme sources.

Start the REPL for your target in the second terminal. The prompt accepts multiple forms, including multiline expressions. Use `,cancel` to discard incomplete input and `,quit` to leave the app running.

```scheme
model
(import (open app/model))
(update model '(increment))
(dispatch! '(increment))
model
(cdr (assq 'bounds (ui-tree)))
```

The REPL evaluates Scheme in the running process, on the UI thread between frames. `model` refers to the current state at the beginning of each submission. `dispatch!` enqueues an application event for the next update. Inspect its effect in the following submission. Definitions and imports survive until a successful reload or restart. An expression error returns to the prompt. Evaluation has full application privileges. Only run code you trust. Long computations block rendering and input.

For scripts or a quick look, use one of these commands.

```powershell
moi repl --target windows --expression '(+ 1 model)'
moi inspect --target windows
```

The inspector prints the hierarchy in layout order. Each line shows the node ID, role, key, label, current bounds in logical units (`x y width height`) and flags such as `focused`, `disabled` or `selected`. The REPL's `(ui-tree)` returns a nested association list with the same data. Canvas-only programs return `#f`.

Below the tree, `moi inspect` lists the root view, mounted memoized components and lazy rows, and their [signal and computed dependencies](reactive.md). Each `@` ID belongs to one calculation or signal. The numbers in `inputs` are direct dependencies. `runs` counts successful evaluations and `time` shows their cumulative wall time in microseconds, including work performed inside the builder. Timings can overlap. A new component or replacement of its input values starts a fresh measurement.

Use `(ui-graph)` in the REPL to get the same information as a list of association lists. For example, inspect the names and evaluation counts before and after an update.

```scheme
(map (fn [entry]
       (list (cdr (assq 'name entry)) (cdr (assq 'runs entry))))
     (ui-graph))
```

The dependency report follows mounted readers and excludes stored signal values. It does not evaluate the builders. Timing is enabled in the live host. Ordinary builds omit the inspector.

The development host used by `dev` and `profile` includes the Chez compiler and all public moi libraries. On Android, the project’s imports still determine whether the build includes the camera and network permissions. Regular `build` and `run` use Petite Chez with the standalone application. The [release isolation test](testing.md#release-packages) checks the packaged Windows and Android demos for development code.

## Pick a control

Start `moi dev` and use a second terminal. Omit `--target windows` for an ARM64 phone. The editor always opens on the development computer.

The inspector marks [automatic keys](views.md#keep-identity-stable) in the selected element's details. JSON snapshots include `automaticKey` alongside the readable `key`. Use the mounted node's `id` to track it across snapshots. A display name such as `text#0` can appear in more than one group.

```powershell
moi inspect --target windows --pick --editor zed
moi inspect --target windows --site definition --editor code
moi inspect --target windows --site painter
moi inspect --target windows --json
moi inspect --target windows --reset
```

Click or tap once to outline the frontmost visible element and open the call that created it. The picker consumes that gesture. Choose `--editor code` for VS Code. With an editor the CLI waits up to one minute. Use `--pick` alone to arm the picker and return immediately, then `--editor zed` to open the last selection. Escape cancels a pick. Reset clears the outline. Successful reloads clear the selection.

The JSON snapshot lists nodes in tree order with depth, identity, label, flags, full and clipped bounds, requested width and height constraints and a source location when available. Each axis gives a flex weight, minimum and maximum. Zero weight means fixed size and a null maximum means unbounded. The actual rectangle also depends on the parent and available space. Coordinates use logical units.

`source` points to the outer component call, shorthand or direct constructor. `definition` points to the shared constructor. `sites` lists the intervening calls with one-based lines and columns, including the invocation and template for an annotated macro. `component` identifies the view and `path` gives the keys from the root, so two rows can each contain an `edit` button. Use `moi inspect` for the selected call chain or search by key or component in the HTML report. Calls through procedure values, generated forms without reader annotations and REPL expressions may lack a location. The picker needs a mounted UI tree. Treat snapshots as private because they can include local paths and visible labels.

For a named [drawing region](canvas.md#inspect-a-drawing), the default editor jump opens its marker. Use `--site call` to open the surrounding component, `--site definition` for the shared constructor, or `--site painter` for the drawing function. Without `--editor`, these flags print the location. A directly referenced `defn` links to its definition. An inline or dynamically supplied painter links to the expression that supplies it. The snapshot keeps `selection` as the node ID, adds the selected `region` key, and lists each node's `painter` and `regions`. Unpainted layout slots remain in the tree but don't intercept picks.

## Trace a rebuild

Run `moi inspect --target windows --output report.html` and open the file in a browser. Select a frame with the pointer or arrow keys. The detail panel shows timing and activity for that interval. Choose **Dependencies** to follow a signal through its readers or jump to another frame containing the same computation. Choose **Elements** to search the current hierarchy and compare requested constraints with visible bounds.

The report works offline and contains one snapshot. The graph and tree show the moment of capture. Selecting an older frame highlights matching cells still mounted. GC and update totals cover the interval between presentations and can overlap other work or exceed the active frame time. Bars are capped at that frame time. Export again for a fresh snapshot. The command replaces the named HTML file.

`moi inspect --json` includes the currently mounted `graph` and a `timeline` with the last 360 presentations. Each entry in `timeline.changes` corresponds to the row at the same index in `timeline.samples`. Look up timings by name in `timeline.columns` as in [profiling](profile.md).

* A `model` entry names the event that replaced the model. For records of the same type it lists top-level fields whose identities changed under `eqv?`. It skips payloads and values.
* A `write` records a changed signal's ID and version. A `build` marks a first evaluation. A `rebuild` lists the previous input IDs with newer versions at reevaluation, including dependencies dropped by a conditional branch. A write alone need not cause a rebuild.
* Cell IDs connect events to the current graph. A replaced computation can remain in the history after leaving the graph. The inspector retains up to 64 events per interval, marking overflow with `truncated`. Each event lists at most 64 changed inputs or checks the first 64 record fields.

The numeric `profile` export omits the named activity log. Choose it for sharing timings without UI labels, paths, event names or field names.

## Preview a component

Use the running UI session as a canvas for a throwaway component. Pass a sample model directly or import an exported view from a project library loaded by the session. These commands create a sample, edit its root properties, restore its original styling and return to the app.

```powershell
moi preview --target windows --expression '(import moi/view) (defstruct Sample title) (defview tile [s] (view/button :action s.title (quote (save)))) (tile (Sample "Save draft"))' --width 320 --height 96 --theme day
moi preview --target windows --theme night --radius 18 --font-size 21 --selected
moi preview --target windows --restore
moi preview --target windows --reset
```

Each edit reevaluates the sample in a fresh application environment. It can read `preview-width`, `preview-height` and `preview-theme`. Defaults are 360 × 640 logical units and `day`. The available themes are `day`, `night` and `high-contrast`. The sample scales down to fit the safe area. Use `--disabled` to test disabled styling. Root overrides persist until `--restore` or a new expression. A failed evaluation or layout keeps the previous preview. A paint failure returns to the app and records `previewError` in `inspect --json`.

The preview uses a separate tree and consumes UI input. Press Escape, send the Android back key or use `preview --reset` to close it. The original model and dispatch procedure are absent from the sample environment. The app's own timers and effects continue. As in the REPL, use trusted, side-effect-free sample code. Imported libraries share the process and can perform I/O.

## Tune one animation

Trigger a transition in the running app and enter `,motion` at the REPL. Select a row by key and slot with `,motion select panel y`, then try `,motion scrub 0.1`, `,motion spring 4 0.72` and `,motion replay`. Use `,motion copy` to print the curve and `,motion reset` to return to the app’s own sample. See the [complete motion controls](motion.md#tune-a-running-animation) for scoped selection, reversals and reduced motion.

The CLI accepts the same operation as a single quoted argument. Each invocation uses the selection in the current development session.

```sh
moi motion --target windows
moi motion "select panel y" --target windows
moi motion "scrub 0.08" --target windows --json
moi motion copy --target windows
moi motion reset --target windows
```

JSON reports include `reduced` and a `tracks` array. Each track has `id`, `component`, `key`, `slot`, `selected`, `paused`, `moving`, `value`, `target`, `velocity`, `seconds` and `curve`. The selection applies to one mounted tree. A history pause freezes its clock too. You can step or scrub manually while paused.

## Slow down motion

Run `moi inspect --target windows --speed 0.25` for quarter speed. Choose a factor from 0.01 to 1. This scales the mounted UI's animation clock, including layout transitions, scrolling and painter animations. Timers, input timestamps and media playback keep real time. Reduced motion still takes precedence. Use `--speed 1` for normal speed or `inspect --reset` to clear all visual overrides.

## Transport and tests

Use one session per SDK checkout and target. The CLI uses a local, current-user pipe to reach the watcher. Keep the application in the foreground. Windows loads code from a session directory. Android installs a debug variant with `.moi_dev` appended to the app ID, then uses ADB `run-as` to transfer code into its private files. No device network connection is needed. Use a trusted project and device. Closing the watcher leaves the development package installed for the next session.

Run `moi test --suite live --target windows` or `moi test --suite live --target x86_64 --serial EMULATOR_ID`. The test uses an isolated counter, edits a view and reducer, checks keyed focus and process identity, introduces a syntax error and incompatible schema, and restarts the running app. The Android test removes only its disposable package.

On Windows the test also holds the command file open to block reading or deletion. The app waits for the file to become available and consumes it before evaluating the command. A sequence of 25 state changes checks that each command runs once and in order.
