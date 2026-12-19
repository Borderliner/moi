# Editing moi applications

Hover over `screen/mount-at`, `screen/render-at!`, `screen/focused?`, `screen/role` or `screen/accessible-name` in a test importing `moi/test/screen`. Each entry describes its arguments, result and a usage example.

Starting with moi 0.60.0, both clients use the same hover entries for `moi/build` settings and [native view elements](native-views.md). For a [distribution](distribution.md#distribution-flavors), run `moi deps . --flavor ocean`, set `MOI_EDITOR_FLAVOR=ocean` in the editor environment and restart the language server. Set `MOI_EDITOR_MODE=release` for release pins. The default is debug. Omit the flavor for shared pins only.

Install the [moi SDK](../README.md#installation) and run `moi help` in a new terminal. Download `moi-language-0.44.0.vsix` for VS Code or `moi-zed-0.44.0.zip` for Zed from the [SDK 0.71.0 release](https://github.com/moi-meta/moi/releases/tag/v0.71.0). Editor clients have their own version. Both use the installed SDK’s local language server. An Android device is optional.

### Try a definition before saving

Run `moi dev Counter --target windows`. In the same SDK installation, open `Counter/app/model.moi` and change the increment amount without saving. Put the cursor in `update` and open **Code Actions**. Choose **moi: Try update in running app (windows)**. You can also select a complete top-level `defn`, `defview`, `defevent` or `defmemo`. Each running target has its own action.

**moi: Undo last live edit** restores the previous behavior while keeping the current model and editor buffer. Saving a buffer reloads the project from disk and clears temporary definitions on success. If the action is missing, check that the file parses, the watcher is ready, and your editor and terminal use the same SDK. See [the full walkthrough](development.md#try-one-function).

### Step through events

Place the cursor inside a `defevent` in an active `moi dev` project. In **Code Actions**, choose **Record model history** to keep 60 snapshots of all fields. For models with sensitive data, start from the terminal with [field exclusions](development.md#what-gets-recorded) instead. The action list follows the recording mode for each target.

Choose **Pause on latest model** or **Step back one event**. The app renders that snapshot and the editor reports its ID, event and changed fields. Open Code Actions again to step forward, resume from the latest state or branch from the displayed ID. Branching drops later events and cancels pending work. **Clear history and stop recording** returns to the live model. Use `moi history --target windows` for the full event list and selected model preview. See [rewind and effects](development.md#what-happens-to-effects).

### Inspect an animation

In a `defview` or `defmemo`, open **Code Actions → moi: Inspect live animations** after a transition. The result shows a track and its curve. Run `,motion` in the [REPL](development.md#tune-one-animation) for the full list and select a track with `,motion select panel y`. Reopen Code Actions to pause, step by 1/60 s, resume, replay or reset that selection. To keep the settings, paste the expression printed by `,motion copy` into your view.

### Explore the API

Hover over `ui/row`, `ui/column` or `ui/spacer` to see how [automatic keys](views.md#keep-identity-stable) work. Hover over `key` in a `ui/each` form for item identity.

Hover over `async/flush` for shutdown ordering, `async/watch` for polling under load and `view/field` for how to reject an edit. In [Sona](../examples/sona/sona/), hover over exported helpers or follow them to their declarations.

## Editing tests

Open a project test with `(import (open moi/test) moi/test/screen)`. The clients highlight named cases, expectations and the comparison arrow. Hover over `expect` for both signatures or `screen/tap!` for its event result. Go to Definition follows a row parameter in a `test-each` body and a resource in a `with-fixture` cleanup expression. Run a focused case from the terminal with `moi test . --filter increment`. See [testing an app](testing.md#testing-an-app).

## Highlighting moi declarations

Update the extension to get the highlighting fix. The language server handles
navigation, diagnostics and hover help. Each editor supplies its own syntax rules.

Open [the counter](../examples/minimal.moi) and check the language mode is
**moi**. In `(defevent update [count event] ...)`, `defevent` is a keyword,
`update` is a function name and both parameters are identifiers. The theme
chooses the colors. The same rules apply to `defn` and `defview`, even when
the name and parameter list are on different lines.

Import `moi/async` to complete `async/flush` and inspect its stop-only contract, deadline and error handling. Both clients use the SDK language server.

With SDK 0.71.0 and clients 0.44.0, try this reducer in either editor.

```scheme
(import)
(defevent update [count event]
  (on (add amount)
    when (positive? amount)
    => (+ count amount))
  (else => count))
```

Type `wh` after a pattern to complete `when`. Hover over `on`, `when`, `=>` and `else` for their roles. Go to Definition on `amount` in the guard or result jumps to the payload binding. Format Document separates event patterns, guards and results. Try [value matching](language.md#match-a-value) for the corresponding bracketed clauses.

Both clients support brace pairs, nested record patterns and `defstruct`. They highlight `defmemo` as a
function declaration and `defsignal` and `defcomputed` as value declarations.
Use SDK 0.40.0 or later for reactive syntax. In the
[signal counter](../examples/signals.moi), go to the definition of `@caption`
to see how the button caption is calculated.

## VS Code

Download [moi-language-0.44.0.vsix](https://github.com/moi-meta/moi/releases/download/v0.71.0/moi-language-0.44.0.vsix). Choose **Extensions → … → Install from VSIX…**, or run the following command.

```sh
code --install-extension moi-language-0.44.0.vsix
```

Open a trusted folder containing a `.moi` file. To inspect generated code, put the cursor on a macro and run **moi: Show Macro Expansion**. VS Code opens it in a second editor. To change the launcher, set the user setting `moi.server.path` to an absolute path to the executable such as `C:/src/moi/moi.cmd` or `/opt/moi/moi`. Restart VS Code after changing PATH or the setting.

## Zed

Download and extract [moi-zed-0.44.0.zip](https://github.com/moi-meta/moi/releases/download/v0.71.0/moi-zed-0.44.0.zip) into a directory you can keep. Install [Rust via rustup](https://rustup.rs/). In the command palette, run **zed: install dev extension** and select the inner directory containing `extension.toml`. In a checkout, select [editors/zed](../editors/zed) directly.

Zed builds a WebAssembly adapter and the pinned Tree-sitter Scheme grammar. The first build needs internet access. See [Zed's extension setup](https://zed.dev/docs/extensions/developing-extensions) for the Rust target and WASI SDK. Open a trusted project and choose a `.moi` file. The status bar should show **moi**. The extension also recognizes `.sls` dependencies.

If a checkout provides your CLI, use an absolute path to the launcher in Zed's settings. Adjust the paths to your system.

```json
{
  "lsp": {
    "moi": {
      "binary": {
        "path": "C:/src/moi/moi.cmd",
        "env": { "MOI_SDK": "C:/SDK" }
      }
    }
  }
}
```

## Open an imported module

Use **Go to Definition** on a path in `import` (Ctrl+click on Windows). For example, `moi` opens `scheme/moi.sls`, `moi/view` opens `scheme/moi/view.sls` and `(open sona/model)` opens the project's `sona/model.moi`. Both sides of `moi/canvas:draw` lead to the same module. Hover over the path for a preview of its exports. A selected name in `(only moi/view at)` takes you to the individual definition.

For a package such as `moi-mpv`, run `moi deps examples/sona` once from this checkout. The editor opens the verified source for the version pinned in `moi.json`. It never downloads dependencies in response to a click. A missing package or a built-in Chez library has no local link.

## Package-defined forms

Run `moi deps .` after cloning or changing a pin, then reopen the document. Both editors read [package metadata](extensions.md) from the verified archive. A local library with the same name keeps its own documentation. The SDK retains help for older catalog archives by checksum.

Try `forms/validate-fields` in Daybreak. Hover for an example, use Go to Definition to open the macro and repeat a key to see a diagnostic. In Relay, try completion on `receive` in a `channels/select` arm. Go to Definition on a received value should stay inside that arm. Format Document and `moi fmt` use the same layout rules. With missing packages, the reader and local code still work. The server never executes third-party transformers.

## Hover and signature help

Both editors get help from the SDK's `moi lsp`. If your editor still shows generated code on hover, check which SDK the launcher uses and restart the language server after updating it. The original 0.31.0 extensions work with the updated server.

Hover over an SDK binding to see its arguments, purpose, result and a short example. This includes native services such as `playback/seek!`, `files/read-text`, `database/query` and `http/request`. Completion and signature help use the same reference. The server follows imports, so these two buttons get different examples.

```scheme
(import
  moi/ui
  moi/view)

(ui/button "Save" (on-click '(save)))
(view/button :save "Save" '(save))
```

In [Daybreak’s agenda](../examples/daybreak/day/agenda.moi), hover over `canvas/region` or its opening parenthesis to see how to [mark a drawing for the live inspector](canvas.md#inspect-a-drawing). The example follows your import prefix, so `moi/canvas:draw` shows `draw/region` and `draw/rounded-rect`.

Hover over `on-change` inside a checkbox or field to see what the control expects. A checkbox takes an event. A field takes a function that converts new text into an event.

Common Chez Scheme procedures and forms have the same help. Try `list`, `map`, `filter`, `let` or `format`. In an import clause, hover over `import`, `open`, `prefix`, `only`, `except` or `rename` to see which names become available.

```scheme
(import moi/ui)
(ui/text (format "~a open" (length (list 'read 'walk))))
```

In `.moi` files the server uses the application prelude. In `.sls` libraries it follows explicit Scheme imports, including prefixes and renames. Local bindings take precedence. The built-in reference covers common operations and works offline. Built-ins have no project file for **Go to Definition**.

For your own code and other libraries, the server shows the signature and any available docstring. Include a result and example in the docstring to make them visible at the call site. A direct alias such as `(def at view/at)` inherits the original signature and help, even across library boundaries. Give the alias its own docstring to override the inherited description. Go to Definition still opens the alias.

```scheme
(defn double "Return twice n. For example, (double 4) returns 8." [n] (* 2 n))
```

Hover help distinguishes the bindings generated by `defstruct`. For example, `(defstruct Counter [count 0])` gives you a named constructor `(Counter-new [count 3])`, a predicate `(Counter? value)`, a reader `(Counter-count record)` and the update macro `(Counter-update record [count 1])`. The server reads field names without evaluating defaults.

Inside a function or view, hover and **Go to Definition** also find helpers defined in that body. For forms without a docstring slot, such as `defview`, write a block of `;;;` lines immediately above the definition. The editor renders the block as Markdown. A docstring takes precedence. Ordinary `;;` comments stay private.

```scheme
(defview row [height child]
  ;;; Place the control at horizontal offset `x` using the full row height.
  ;;; **Example**  `(place 0 54 child)`
  (defview place [x width el] (view/at x 0 width height el))
  (place 0 54 child))
```

## Try the editor

1. Open [Tasks](../examples/tasks/main.moi). Use **Go to Definition** on `task-card` to open the view in [card.moi](../examples/tasks/tasks/card.moi).
2. In the view, type `task.` to see the fields. Navigate from `task.completed?` to its declaration. Undo the edit.
3. Return to `main.moi`. Go to the definition of `view/run` in the imported Scheme library. Use **Find All References** there to locate the application call.
4. Hover over `ui/text` and then `font-size` to compare help for a view and one of its properties. Try **Format Document** to preview two-space indentation.

For external dependencies, run `moi deps MyApp` once to populate the local source cache. The server follows import sets, re-exports, aliases and local bindings. Field inference works best with directly constructed records and simple aliases. A parameter named `task` can receive hints from a visible `Task` type. Only a known receiver produces a missing-field diagnostic. A custom macro or an arbitrary function can return a value whose type the editor cannot infer.

## Terminal and CI

```sh
moi fmt MyApp --check
moi lint MyApp --check
moi check MyApp
```

The first command checks formatting without writing. Omit `--check` to format files. Lint is read-only. The full compiler check also resolves user-defined macros and dependencies in a trusted project. Other editors can start [`moi lsp`](language.md#language-server) over stdio.

## Building the clients

From the repository root, use Node.js with npm and [vsce](https://github.com/microsoft/vscode-vsce) on PATH. On Windows, set `MOI_NPM_JS` and `MOI_VSCE_JS` to the absolute paths of `npm/bin/npm-cli.js` and `@vscode/vsce/vsce` for direct execution with Node.

```powershell
moi tools package-editors
```

This stages a clean VSIX and Zed source ZIP under `build/editors`. Use `-Checkout` to make a local VSIX tied to this checkout and `MOI_SDK`. Keep that file private. The Zed adapter also accepts `MOI_EDITOR_CLI` and `MOI_EDITOR_SDK` at build time for local testing. Leave them unset for portable builds.

```sh
rustup target add wasm32-wasip2
cargo build --manifest-path editors/zed/Cargo.toml --locked --release --target wasm32-wasip2
```

To test highlighting, point the grammar tests at the `scheme.wasm` built by
Zed for this extension. A development installation normally places it in
`editors/zed/grammars`. The tests run VS Code's TextMate tokenizer and Zed's
Tree-sitter queries against the same declarations, bindings and calls.

```sh
npm ci --prefix editors/test
node editors/test/highlights.cjs editors/zed/grammars/scheme.wasm
```

`moi test` exercises the shared reader, formatter, import index and stdio protocol. For the VS Code test, first run `moi deps examples/sona` and `moi deps examples/daybreak`. Then install the extension dependencies with `npm ci --prefix editors/vscode` and run the [extension test host](https://code.visualstudio.com/api/working-with-extensions/testing-extension) with `editors/vscode` as its development path and `editors/vscode/test/extension.js` as its test path. Use a fresh profile with the SDK on PATH. To check Zed's diagnostic updates, open a scratch file and enter the following.

```scheme
(import)
(defstruct Task id title)
(def task (Task 2 "Test"))
task.missing
```

The diagnostic should underline `missing`. Change it to `title` and confirm that the diagnostic clears.
