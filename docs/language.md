# The moi application language

Use `.moi` for application code. Chez reads, expands and natively compiles the program. A `.sls` library or a `.ss` script keeps its Scheme environment. These files can share ordinary procedures, records, immutable models, UI elements and event lists without adapters.

For example, `(import moi/ui moi/view)` brings in `ui/button` and `view/run`. The [counter](../README.md#a-counter-in-moi) uses both. For a Chez library, see [using the macros from Scheme](syntax.md) and [teaching the editors your own forms](extensions.md).

Use `moi check main.moi` to compile a program without launching it. In a project
with `moi.json`, run `moi build .` or `moi test .`. The latter runs files
ending in `.moi` and `.ss` under `tests/`. Import `(open moi/test)` for [named tests and assertions](testing.md#testing-an-app). Give each library one source file.
If you keep both entry files during migration, pass `main.moi` or `main.ss`
explicitly to select one.

## Format and lint

Run `moi fmt MyApp` or `moi fmt file.moi` to normalize spacing and two-space indentation. The formatter puts each import set on its own line and groups exported names in rows of up to five. Short lists such as `(export initial update)` stay on one line. An export `rename` groups up to five pairs per line. Comments and blank lines keep groups separate.

Outside export lists, the formatter preserves existing line breaks. It also preserves comments, grouped delimiters, strings and quoted data. Directory mode visits `.moi` files, skipping links, hidden directories, assets and build outputs. Check formatting without writing in CI with `moi fmt MyApp --check`.

`moi lint MyApp --check` reports source locations and fails on diagnostic errors. Lint is always read-only. It uses the same annotated reader, import checks, application syntax and view macros as the compiler. Editor checks expand SDK forms in isolation. Use `moi check` for full binding checks and custom macro expansion in a trusted project.

Lint also checks fields on known record and model values, including imported constructors. For a `{Task ...}` pattern it reconstructs the visible record shape without evaluating the model defaults. A parameter with an unknown type can receive a completion hint without a missing-field error. The index follows library exports, prefixes, renames, `only` and `except`. Run `moi deps MyApp` after cloning a project with external packages. The CLI keeps verified Scheme sources under `build/editor-packages/<sha256>` for offline navigation. The editor never downloads or executes project packages.

## Language server

Run `moi lsp` over standard input and output. Use a language client with UTF-16 positions and local file URIs. The server reads unsaved edits, follows imports, and supports completion, definition, references, hover, signature help and document formatting. Use a dot after a known record or model and a slash after an import prefix. Hover shows [call syntax and documentation](editors.md#hover-and-signature-help). To inspect a Chez expansion explicitly, send `moi/expand` with the same parameters as hover.

The index follows constructor values and simple aliases. It uses matching type and parameter names as completion hints. Values flowing through arbitrary calls can have unknown types. Diagnostics cover the reader, application vocabulary, SDK syntax and view forms, plus known fields. The server treats project libraries as source data. Use `moi check` to validate the complete application. References cover open buffers and project source files. A save refreshes the disk cache.

## Migrate a Scheme app

```sh
moi migrate Counter
moi migrate Counter --output CounterMoi
moi check CounterMoi
moi test CounterMoi
```

The first command previews changes with file locations. The second writes
to a new directory. You can also migrate one file with
`moi migrate model.sls --output model.moi`. Nothing overwrites the original.

The converter uses Chez source spans to change straightforward declarations,
namespace prefixes, field aliases and simple reducers. It leaves strings,
comments and quoted data intact. Review custom records, macros, complex imports
and standalone event matches by hand. A `REVIEW` item prevents writing the copy.
For a mixed project, migrate files individually and keep low-level libraries
in Scheme. Check bindings and rerun tests before adopting a migration.

The converter recognizes the [old and current UI import pairs](views.md).
With only `(moi ui)` in a Scheme file, `ui/` selects the named-property API.
For an older positional import, use `ui:` before migration or rename the
library to `(moi view)` explicitly.

For existing `.moi` files, run `moi migrate main.moi --output updated.moi`.
The converter shortens imports, expands one-letter prefixes to the library
name and updates references. For example, `(prefix (moi theme) t/)` becomes
`moi/theme` and `t/day` becomes `theme/day`. Direct imports become explicit
`open` forms. Resolve any duplicate namespaces with a descriptive alias.

Directory mode copies regular project files and assets and converts `.moi`,
`.ss` and `.sls` sources outside `assets/`. It skips hidden paths, links, `dist/` and
`build/`. Check any external dependencies relative to the new location.

## A complete program

`app/model.moi` defines a library. The path follows the library name.

```scheme
(library (app model)
  (export Task Task-new toggle-task update)
  (import)
  (defstruct Task id title [completed? #f])
  (defn toggle-task [id] (list :toggle id))
  (defevent update [task message]
    (on (toggle id)
      when (= id task.id)
      => (Task-update task [completed? (not task.completed?)]))
    (else => task)))
```

`main.moi` imports the constructor and starts the event loop.

```scheme
(import
  moi/view
  (open app/model))
(defview view [task]
  (view/button task.id task.title (toggle-task task.id)))
(view/run (Task-new [id 1] [title "Water the plants"]) update view)
```

## Imports

In a `.moi` file, import a path to use its final segment as the namespace.
Write one import per line. The compiler adds the trailing slash.

```scheme
(import
  moi/ui
  moi/canvas
  moi-forms:forms
  app/model)
```

| Import entry | How you call it | Names in scope |
| --- | --- | --- |
| `app/model` | `model/update` | All exports under `model/` |
| `app/model:tasks` | `tasks/update` | All exports under `tasks/` |
| `(only app/model update)` | `update` | Just `update` |
| `(open app/model)` | `update` | Every export directly |

Pick one of these forms for a library. A qualified import keeps the source visible
at each call. Use `only` for a few direct names or `open` when a module supplies
many names used together. If two paths end in `model`, give one an alias.
Different unqualified bindings with the same name conflict.

Slashes separate library components. `moi/canvas` names `(moi canvas)`, while
`moi-forms` names the single package library `(moi-forms)`. A colon inside
an import path introduces an alias. It has no effect on the package name,
version or dependency pin. Use `forms/validate` after importing `moi-forms:forms`.

Use **`/` for an import, `.` for a field, and a leading `:` for a literal**. That gives three visually distinct jobs to three characters. Keep `?` for predicates and `!` for operations with side effects.

## Modules and vocabulary

A program starts with one `(import ...)`. A library has one `(library (name ...) (export ...) (import ...) body ...)`. The short forms work in both, as well as in previews and the application REPL. Scheme libraries in `.sls` files use standard Chez imports. Existing parenthesized imports and nested `only`, `except`, `rename` and `prefix` sets keep their meaning. For example, `(prefix (rename (only (shop) price) (price total)) cart/)` binds `cart/total`. Chez resolves the entire identifier after import transformations. Division `(/ width 2)`, `call/cc` and `call/1cc` still work. Give exported dotted Scheme names a plain local name via `rename`.

The application prelude supplies ordinary Chez expressions, data and procedures plus [the syntax forms](syntax.md). Keep `let`, `let*`, `if`, `cond`, `case`, `when`, `unless`, `and`, `or`, `map` and `filter`. Put low-level Scheme definitions and macros in a `.sls` library and import its public bindings. This vocabulary is a readability constraint. Applications and their dependencies are trusted native code.

| Intent | Application | Scheme equivalent |
| --- | --- | --- |
| Bind a value | `(def pi 3.14)` | `(define pi 3.14)` |
| Name a function | `(defn twice [n] (+ n n))` | `(define (twice n) (+ n n))` |
| Pass a function | `(fn [x] (+ x 1))` | `(lambda (x) (+ x 1))` |
| Multiple arities | `(fn case [() 0] [(x) x])` | `(case-lambda [() 0] [(x) x])` |
| Immutable record | `(defstruct Point x y)` | `define-record-type` with immutable fields |
| Model with defaults | `(defstruct Count [n 0])` | `define-model` |
| Keyed view | `(defview title [s] ...)` | `define-component` |
| Writable signal | `(defsignal clicks 0)` | `(define clicks (reactive/signal 0 'clicks))` |
| Read a cell | `@clicks` | `(reactive/get clicks)` |
| Derived cell | `(defcomputed twice (* 2 @clicks))` | `(define twice (reactive/computed (lambda () (* 2 (reactive/get clicks))) 'twice))` |
| Memoized view | `(defmemo badge [title] ...)` | `define-component` with `view/memo` |
| Message reducer | `(defevent step [s msg] ...)` | Procedure matching event tags and payloads |

The right-hand spellings in application code are errors even in nested bodies, under an import alias or as a local binding. Errors identify the file, line, column and replacement. `'define`, strings, comments, quoted lists and code generated by hygienic macros are unaffected. Put custom record protocols, mutable fields or a macro implementation in a Scheme library.

`def`, `defn` and `fn` accept a docstring before the value or parameters. Use `(doc name)` on a binding. Use `case` for distinct arities and `& rest` for a final variadic pattern. Thread values through `->`, `->>` or `as->`. `if-let` and `when-let` destructure only the truthy branch. [Model updates](runtime.md#immutable-models) name changed slots and return a new value. The original stays valid. A handler takes state and a message, matches the tag and payload length, and ends with `(else => fallback)`. Return a state or state with effects. A button carries its message to the event loop.

Use [reactive declarations](reactive.md) to give a component its own tracked reads. `defsignal`, `defcomputed` and `defmemo` accept an optional docstring after the name. A computed expression runs on demand. A memoized view uses its arguments as inputs and its name as the default key.

In `.moi`, a leading `@` on a name reads a cell and subscribes the current computation. Pass the cell itself to operations such as `(reactive/update! clicks add1)` or `(reactive/peek clicks)`. With an imported cell, `@shop/selected.owner.name` reads `shop/selected` first and then follows the fields. Use `(reactive/get (choose-cell mode))` for a cell returned by an expression.

Reserve the leading `@` for reads when naming bindings. Quoted symbols such as `'@clicks` remain data. Inside quasiquote, `,@` still introduces splicing, so use `,(reactive/get clicks)` to insert a single value. Scheme files keep their standard reader and use `reactive/get`.

## Immutable records

A single declaration covers both application state and domain data. Use bare names for required fields and `[name default]` for optional ones.

```scheme
(defstruct Task id title [completed? #f] [favorite? #f])
(def task (Task-new [title "Read a book"] [id 1]))
(def finished (Task-update task [completed? #t]))
(defn caption [{Task title [favorite? as pinned?]}]
  (if pinned? (string-append "★ " title) title))
```

- `Task-new` requires each bare field exactly once. Named values evaluate once in written order. Omitted defaults then run in declaration order. An explicit `#f` counts as supplied.
- `Task` is still a first-class positional constructor. It takes **all** fields in declaration order, including those with defaults. Use it with `apply` to restore data.
- `Task-update` validates the source before evaluating replacements in written order. It copies unchanged fields without rerunning defaults. A call with no replacements returns the source.
- `Task?`, `Task-title` and `task.title` test and read instances. Export generated names individually. Reserve the field names `new` and `update`. A record does not implicitly create a reactive cell.

## Match a value

```scheme
(defn result-title [reply]
  (match reply
    [(:ok {Task title completed?})
      when completed?
      => title]
    [(:ok {Task title}) => (string-append "Open · " title)]
    [(:error message) => message]
    [else => "Unexpected response"]))
```

Read each clause as `[pattern when test => result]`. Omit `when test` for an unconditional match. `(:ok value)` is shorthand for `(list :ok value)`. The expression runs once. Clauses run in order. A bare name binds, `_` discards and `:ok` matches the symbol `ok`. Strings, numbers, booleans, characters and quoted data match by value. List and vector patterns check length unless they end with `& rest`. A record pattern checks its type before reading any field. A failed shape or false guard tries the next clause. Finish with `[else => fallback]`. Each result can contain several expressions. They run in order and the last one supplies the return values. Pattern names are visible only in that clause's guard and body.

In `defevent`, write `(on (tag payload ...) when test => result)` and finish with `(else => fallback)`. The first name in the message pattern is the literal tag. See [message examples](runtime.md#matching-messages). Use braces for record parameters in `defn`, `fn`, `defview` and `defmemo`. In a binding a wrong shape raises an assertion. Choose `match` when a mismatch is expected.

## Upgrading from 0.55

Preview the edits, then create and verify a sibling project.

```sh
moi migrate MyApp --from-055
moi migrate MyApp --from-055 --output MyApp56
moi fmt MyApp56
moi test MyApp56
moi check MyApp56
```

The converter adds `on` to event clauses, changes guard markers from `:when` to `when` and inserts `=>` before results in both `defevent` and `match`. It keeps comments, strings and quoted messages. Review any SDK version pin in the new project. Update uses of the macros in Scheme libraries separately. The lower-level Scheme `event-case` syntax is unchanged.

## Upgrading from 0.54

Preview with `moi migrate MyApp --from-054`. Add `--output MyApp56` to write a sibling copy. Use this flag only on pre-0.55 application sources. It includes the event and match conversion above, removes the positional field wrapper, converts record patterns and keeps a small `make-Name` forwarding function for existing callers and exports. Remove that function once all callers use `Name-new`. Project migration with this flag copies Scheme files unchanged. Update any macros used directly from those files separately, then run `moi test MyApp56` and `moi check MyApp56`.

Replace `defmodel` with `defstruct`, change `make-Name` to `Name-new` and update exports. Remove the single field-list wrapper from older positional declarations. This matters even for two fields, because `(defstruct Point [x y])` now declares **one** field named `x` with default expression `y`. Write `(defstruct Point x y)`. In application patterns, replace `(fields Point x y)` with `{Point x y}`. Scheme libraries keep `(fields ...)`. Check uses of `_` in handlers because it now discards the value.

## Fields and patterns

```scheme
(defstruct Point x y)
(defn distance [start end]
  (let ([dx (- end.x start.x)]
        [dy (- end.y start.y)])
    (sqrt (+ (* dx dx) (* dy dy)))))
```

| Goal | Expression |
| --- | --- |
| Compare the same field on two points | `(- end.x start.x)` |
| Introduce a name for later steps | `(bind ([{Point [x as start-x] y} start]) (+ start-x y))` |
| Read through two records | `task.owner.name` |
| Read from an imported value | `shop/current.price` |

Prefer dotted reads for symmetric calculations. The name beside each coordinate tells you which point it came from. A dot in an expression identifier separates nonempty components. The receiver is evaluated once per read, left to right. Each step reads a named field on the actual non-opaque record, including records from Scheme libraries. An invalid receiver or missing field fails at the read with the source location. No setter is implied.

Use a `{Type field ...}` pattern to check the field against a specific imported or locally defined type at expansion. Keep a field name or write `[field as pattern]`. Positional `list` and `vector` patterns nest and support a final `& tail`. Patterns in `fn`, `defn`, `bind`, `if-let` and `when-let` evaluate each input once. Duplicate bindings in the same pattern or parameter list are errors. See [examples and shape checks](syntax.md#patterns-and-branching).

## Reading data

The standard Chez reader handles every form. Brackets group parameters and bindings exactly like parentheses. Write `(vector x y)` for evaluated elements and `'#(x y)` for literal data. Build maps with association lists or hashtables. The frontend groups brace tokens only for record patterns. Braces inside comments, strings and quoted lists retain their Chez meaning. Use `#t` and `#f`. Only `#f` is false.

In expression position `:primary` expands to the symbol `'primary`. Quote preserves data literally, so `':primary` retains the colon. Quasiquote transforms only active unquotes. For example, `(list 'task.id task.id :star)` contains the symbol `task.id`, the ID value and the symbol `star`. Decimal numbers and dotted pairs keep their reader meanings. No new reader syntax leaks into Scheme.
