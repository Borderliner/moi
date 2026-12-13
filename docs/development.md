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

## Transport and tests

Use one session per SDK checkout and target. The CLI uses a local, current-user pipe to reach the watcher. Keep the application in the foreground. Windows loads code from a session directory. Android installs a debug variant with `.moi_dev` appended to the app ID, then uses ADB `run-as` to transfer code into its private files. No device network connection is needed. Use a trusted project and device. Closing the watcher leaves the development package installed for the next session.

Run `pwsh -File tests/live.ps1 -Target windows` or `pwsh -File tests/live.ps1 -Target x86_64 -Serial EMULATOR_ID`. The test uses an isolated counter, edits a view and reducer, checks keyed focus and process identity, introduces a syntax error and incompatible schema, and restarts the running app. The Android test removes only its disposable package.
