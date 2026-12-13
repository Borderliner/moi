# Live development

Create a project with `moi new Counter`, then leave one of these commands running. In a source checkout use `./moi.ps1` in place of `moi`.

```powershell
moi dev Counter -Target windows
moi dev Counter -Serial DEVICE_ID
moi dev Counter -Target x86_64 -Serial EMULATOR_ID
```

Try tapping **Add one** twice. Change the caption to **Add ten** in `main.ss` and change `(+ count 1)` to `(+ count 10)` in `app/model.sls`. Save both. The next tap takes the counter from 2 to 12. The watcher recompiles the entry and its imported project libraries when a `.ss`, `.sls`, `.scm` or `.sps` file changes under the entry directory. It ignores build and hidden directories. Stop and rerun `dev` for assets, manifest, native or framework changes.

## What survives a save

- Chez loads compiled project code into the running application. Each edit evaluates library and program initializers again. Keep one-time work in the `start` event. Use the model for persistent UI state.
- Reload replaces the update, view and error handlers together. It keeps timers, compatible data and the live UI tree. Keep element keys and roles stable to retain focus, editing and motion state. UI descriptions are checked on a temporary tree before switching. Painters, canvas drawing, effects and callbacks run in the actual app. Runtime errors there still follow the [normal error policy](runtime.md).
- The loader matches the old and new initial models by value kind, vector length, record name, field names and mutability. It reconstructs records with the new descriptors, retaining shared references. Prefer acyclic, plain data. Keep examples of nested record types in the initial model. Cycles, procedures, opaque objects, inherited records, a new entry mode or an unknown record type require a restart.
- A compile error leaves the previous code running. Fix the file and save again. An incompatible edit also leaves the previous model intact. To use the last successfully compiled program with a fresh model, tree and timers, run `moi restart -Target windows` in another terminal. Restart sends `stop` to the old program and `start` to the new one. It leaves files on disk intact. Use `moi stop -Target windows` to exit. Match the watcher's target for each command.

## REPL and inspector

With the counter running, open a second terminal and run `moi repl -Target windows`. Substitute your Android target if needed. The prompt accepts multiple forms, including multiline expressions. Use `,cancel` to discard incomplete input and `,quit` to leave the app running.

```scheme
model
(import (app model))
(update model '(increment))
(dispatch! '(increment))
model
(cdr (assq 'bounds (ui-tree)))
```

The REPL evaluates Scheme in the running process, on the UI thread between frames. `model` refers to the current state at the beginning of each submission. `dispatch!` enqueues an application event for the next update. Inspect its effect in the following submission. Definitions and imports survive until a successful reload or restart. An expression error returns to the prompt. Evaluation has full application privileges. Only run code you trust. Long computations block rendering and input.

For scripts or a quick look, use one of these commands.

```powershell
moi repl -Target windows -Expression '(+ 1 model)'
moi inspect -Target windows
```

The inspector prints the hierarchy in layout order. Each line shows the node ID, role, key, label, current bounds in logical units (`x y width height`) and flags such as `focused`, `disabled` or `selected`. The REPL's `(ui-tree)` returns a nested association list with the same data. Canvas-only programs return `#f`.

Only `dev` bundles the full Chez compiler and mounts the session library. Regular `build` and `run` use Petite Chez with the standalone application. To check a set of release archives, run `pwsh -File tests/release-isolation.ps1 -Directory dist/v0.10.0`. It expands both boot files in the Windows ZIP and Android APKs and checks each marker against a fresh development build of the same architecture.

## Transport and tests

Use one session per SDK checkout and target. The CLI uses a local, current-user pipe to reach the watcher. Keep the application in the foreground. Windows loads code from a session directory. Android installs a debug variant with `.moi_dev` appended to the app ID, then uses ADB `run-as` to transfer code into its private files. No device network connection is needed. Use a trusted project and device. Closing the watcher leaves the development package installed for the next session.

Run `pwsh -File tests/live.ps1 -Target windows` or `pwsh -File tests/live.ps1 -Target x86_64 -Serial EMULATOR_ID`. The test uses an isolated counter, edits a view and reducer, checks keyed focus and process identity, introduces a syntax error and incompatible schema, and restarts the running app. The Android test removes only its disposable package.

On Windows the test also holds the command file open to block reading or deletion. The app waits for the file to become available and consumes it before evaluating the command. A sequence of 25 state changes checks that each command runs once and in order.
