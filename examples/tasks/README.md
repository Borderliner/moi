# Tasks

Try checkboxes, favorites and animated reordering with the
[view macros](../../docs/views.md). Run from the repository root with a
[configured SDK](../../README.md#installation). The [parity test](tests/parity.moi) compares layout, accessible names and input through the headless tree before either spelling reaches a renderer.

```sh
moi test examples/tasks
moi run examples/tasks --target windows
moi build examples/tasks --target arm64-v8a --release
```

Check **Sketch** to change the progress count. Star **Read**, then press
**Reverse order**. The star moves with Read because each card uses its task
ID. Press Tab to move between controls and Space or Enter to activate one.
The three sample tasks live in memory and reset on launch.

[main.moi](main.moi) builds the screen. [card.moi](tasks/card.moi) implements
the same task card twice. Compare how they express the checkbox.

```scheme
(ui/checkbox
  (name (string-append "Complete " task.title))
  (checked task.completed?)
  (on-change (toggle-task task.id)))

(tree/checkmark :checkbox (string-append "Complete " task.title)
  task.completed? (toggle-task task.id))
```

The first form names the state and event. The second spells out the key and
uses positional arguments. To try the second card on screen, change
`(task-card task)` to `(explicit-task-card task)` inside `ui/each`.
The [parity test](tests/parity.moi) mounts each version with identical data
and compares bounds, accessibility roles, names, states and messages.
