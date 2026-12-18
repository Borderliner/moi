# Working on this moi app

moi compiles `.moi` applications with Chez Scheme. SDL3 handles windows, input and rendering. The SDK supplies the Android and desktop hosts. Start with the app's files and keep platform glue out of the project.

## Follow an interaction

1. Read `moi.json` for identity, build settings and pinned packages. Check `.moi-version` if present. Bundled files live in `assets/`.
2. In `main.moi`, `view/run` connects the initial model, update function and view. A button's `(on-click '(increment))` sends a message.
3. In `app/model.moi`, `defevent` matches the tag and payload. Return the next model, or the unchanged model in `(else => count)`. Add a case to `tests/model.moi` when changing behavior.
4. The view describes the new screen. Keep rendering free of writes, network calls and timers. Return effects from the update function. Run blocking work through `moi/async` and deliver results as events.

For example, to add ten, put `(ui/button "Add ten" (on-click '(add 10)))` in the column, add `(on (add amount) => (+ count amount))` before `else` in the reducer, and test `(expect (update 2 '(add 10)) => 12)`.

## Write idiomatic moi

- Start an entry file with `(import ...)`. Put one import per line. `moi/ui` gives `ui/`, `moi/view` gives `view/`, and `app/model` resolves to `app/model.moi` with the header `(library (app model) ...)`. Use `(open app/model)` for unqualified exports or `app/model:counter` for `counter/`.
- In `.moi` use `def`, `defn`, `fn`, `defstruct`, `match`, `defevent` and `defview`. Write `(defstruct Task id [done? #f])`, `(Task-new [id 1])` and `(Task-update task [done? #t])`. Use `{Task id}` for typed destructuring. Match events with `(on (timer :refresh dt) when (positive? dt) => next)` and values with `(match reply [(:ok n) => n] [else => 0])`. Omit `when test` for an unconditional clause. Put guarded clauses before their fallbacks. Use `[arguments]` and `task.title` for field access. Chez declarations like `define` and `lambda` belong in Scheme libraries and scripts. Check the exact syntax with `moi docs language`.
- Use `moi/ui` for named properties and `moi/view` for runners and positional constructors. Static UI siblings get automatic keys. Use persistent IDs with `ui/each` and explicit keys for reorderable controls and test selectors. Preserve keyboard focus, accessible names, theme contrast and reduced motion.
- Keep durable state in the model and persist it explicitly. For frequent local updates use `defsignal`, `@name` to read a signal, `defcomputed` for derived values and `defmemo` for a view that updates when the signals it reads change. See `moi docs reactive`.

## Look up capabilities before inventing APIs

Run `moi docs` from this directory. It lists topics and the SDK root. Read a topic with `moi docs views`, for example. Check signatures in the matching SDK's `scheme/moi/` and working code in `examples/`. The [online guides](https://github.com/moi-meta/moi/tree/main/docs) follow the development branch.

| Task | Guide topics | SDK examples |
| --- | --- | --- |
| Events, timers, effects and background workers | `runtime`, `async` | `characters/`, `relay/` |
| Controls, scrolling, forms and navigation | `views`, `ui`, `controls`, `navigation` | `tasks/`, `daybreak/` |
| Responsive layouts, graphics and animation | `layout`, `themes`, `canvas`, `motion` | `daybreak/`, `hello.moi` |
| Storage, SQLite, HTTP, JSON and WebSockets | `services`, `documents`, `async` | `folio/`, `sona/sona/subtitles.moi` |
| Permissions, windows, sharing and notifications | `capabilities`, `system`, `windows`, `integration` | `camera.moi`, `tally/` |
| Sound, playback, metadata and media controls | `libraries`, `services`, `media-session` | `daybreak/`, `sona/` |

Use `moi search QUERY` to find optional packages. Check supported targets with `moi info PACKAGE` before running `moi add PACKAGE`. Keep the resulting pins in `moi.json` and verify them with `moi deps .`. Handle unavailable devices, permissions and optional services.

## Verify the change from the project root

```sh
moi fmt . --check
moi lint . --check
moi check .
moi test .
```

Use `(open moi/test)` for named tests, `expect`, `expect-near`, `expect-raises`, `test-each` and `with-fixture`. Import `moi/test/screen` to simulate input in the same file. Run `moi test . --filter counter` to select cases by name.

Pass `.` explicitly. Bare `moi test` tests the framework. For a live session, run `moi dev . --target windows` on Windows, substituting `linux` or `macos` on those hosts. See `moi docs development` for the REPL, inspector and previews. For a distributable build use `moi build . --release --target TARGET`. Android targets are `arm64-v8a` and `x86_64`. See `moi docs distribution` for signing. Report which targets you actually tested.
