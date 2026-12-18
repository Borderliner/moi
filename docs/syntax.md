# Using moi macros in Chez Scheme

The [`.moi` application language](language.md) includes these forms automatically. The examples below show how to use them in Scheme `.ss` and `.sls` files.

In `.moi` code, use `defn`, `defstruct` and `defview` directly. Write `(import moi/view)` for the `view/` prefix. In a `.sls` library, import `(moi syntax)` and use `(prefix (moi view) view/)` for that same prefix. It adds macros to Chez Scheme. Ordinary imports, `let`, `lambda`, records, tail calls and the moi event loop keep their usual behavior. If a library already uses names like `bind` or `->`, use `(only (moi syntax) defn fn)` or `(prefix (moi syntax) s:)`.

Chez reads `[x y]` and `(x y)` as the same list. Use brackets to make parameters and bindings easier to see. Vectors still use `#(...)`, data lists still need quoting and only `#f` is false. There is no separate reader, map literal or keyword type.

## One reducer, two spellings

These two snippets can live in the same file. Each takes a previous state and a message, validates the payload and produces a new immutable state.

```scheme
(import
  (chezscheme)
  (moi test)
  (prefix (moi state) moi:)
  (moi syntax))

(moi:define-model counter [count 0])
(define (step s msg)
  (moi:event-case msg
    [(add n) (counter-update s [count (+ (counter-count s) n)])]
    [else s]))
```

```scheme
(defstruct Counter [count 0])
(defevent advance [s msg]
  (on (add n)
    => (bind ([(fields Counter count) s])
         (Counter-update s [count (+ count n)])))
  (else => s))

(test "Both reducers add the payload"
  (expect (counter-count (step (make-counter) '(add 3))) => 3)
  (expect (Counter-count (advance (Counter-new) '(add 3))) => 3))
```

Use the same `defstruct` for state and data. `Counter-new` supplies omitted defaults, `Counter` takes every field positionally and `Counter-update` copies an existing value. Ordinary Scheme can still use [define-model](runtime.md#immutable-models). In Scheme files keep `(fields Counter count)` and quote literal symbols in patterns. The equivalent application spelling is `{Counter count}`. See [records and matching](language.md#immutable-records).

`defevent` defines a two-argument procedure with the same dispatch rules as [event-case](runtime.md#matching-messages). The second parameter is the message. Use `(on (tag args ...) when test => result)` with an optional guard. Keep the final `(else => result)` for unknown or malformed messages. An event body may return a state or the usual state and effects.

## Functions and documentation

```scheme
(def limit "Maximum visible rows." 10)
(defstruct Task id title done?)
(defn open-titles "Titles of unfinished tasks." [tasks]
  (->> tasks
       (filter (fn [t] (not (Task-done? t))))
       (map Task-title)))

(defn total "Sum a list or several numbers." case
  [() 0]
  [((list first & rest)) (apply + first rest)]
  [(x y & more) (apply + x y more)])

(open-titles (list (Task 1 "Read" #f)))  ; => ("Read")
(total 1 2 3)                            ; => 6
(doc total)                              ; => "Sum a list or several numbers."
```

`def` binds a value. `defn` binds a procedure. `fn` produces an ordinary procedure, with the same argument syntax as `defn`. A docstring is optional. `(def inc (fn "Add one." [x] (+ x 1)))` also attaches documentation to `inc`. In the [development REPL](development.md), import the library and use `(doc inc)` with the identifier itself. Documentation follows the lexical binding through a rename or prefix. An undocumented binding returns `#f`. An anonymous function by itself has no name to query.

Use `case` to introduce multiple `[(parameters ...) body ...]` clauses. This marker keeps a destructured first parameter unambiguous. Expansion uses `case-lambda`. A trailing `& pattern` receives extra arguments as a list. A function may have one variadic clause, and its minimum arity must exceed every fixed arity. Duplicate or overlapping arities fail during expansion.

## Patterns and branching

```scheme
(bind ([(list first (vector second & tail) & rest) '(1 #(2 3 4) 5)]
       [sum (+ first second)])
  (list sum tail rest))                  ; => (3 #(3 4) (5))

(if-let [(fields Task [title as name]) (find Task? (list (Task 1 "Tea" #f)))]
  name "No tasks")                      ; => "Tea"
(when-let [title (getenv "TITLE")] (display title) (newline))
```

- A name binds the value. `_` discards it. `list` matches a proper list and `vector` matches a vector. Require the exact length or use a final `&` followed by a pattern. List tails share the original list. Vector tails are copies.
- `(fields Type field [other as alias] ...)` reads named fields of a `defstruct`. For example, `(fields Point [x as start-x] y)` binds `start-x` and `y`. The target can itself be a pattern. Scheme libraries can still use the original `[other alias]` spelling. The defining library supplies the accessors, so a local name cannot intercept a field read. Export the type identifier for use in another library. A `defstruct` preserves its declared record name for [hot reload](development.md). It binds its positional constructor, predicate and immutable accessors, such as `Task`, `Task?` and `Task-title`.
- `bind` evaluates each source once, in order. Later sources can use earlier bindings. A single pattern or argument list cannot bind a name twice. Malformed patterns and unknown fields are syntax errors. Values of the wrong shape raise an assertion at runtime.
- `if-let` and `when-let` evaluate their source once and destructure only the truthy branch. A shape mismatch is still an error. The fallback of `if-let` sees the outer bindings. `when-let` skips its body on `#f`.

For a receiver whose type is only known at run time, import `(moi fields)` and use
`(field-ref (field-ref task 'owner) 'name)`. Each read evaluates its receiver
once and looks up a symbol on the actual record, including inherited fields.
A child field takes precedence over a parent field with the same name.
An unknown field, opaque record or non-record raises an assertion. Use a
`fields` pattern when the type is known and you want an expansion-time check.

## Pipelines and views

```scheme
(-> 10 (- 3) abs)                        ; => 7
(->> '(1 2 3) (filter odd?) reverse)     ; => (3 1)
(as-> 3 n (+ n n) (list n n))           ; => (6 6)
```

`->` places the previous value first in each call. `->>` places it last. A bare procedure takes the value as its only argument. `as->` binds a name for each successive expression. The input and each step run once.

In a Scheme library importing `(prefix (moi view) view/)`, use `defview` for functions that return an element.

```scheme
(defview count-label [s [key 'value]]
  (view/label key (-> s Counter-count number->string)))
```

`defview` delegates to `view/define-component`. Its arguments are required names followed by optional `[name default]` pairs. Use `bind` inside the body for destructuring. The returned element owns the key, without an extra node. Use `defn` for helpers that return data, draw directly or return multiple values.

## Reactive declarations

These macros are available through `(moi syntax)` in Scheme and automatically in `.moi`. In Scheme, import `(prefix (moi reactive) reactive/)` for cell operations and `(prefix (moi view) view/)` for the label.

```scheme
(defsignal clicks "Number of taps." 0)
(defcomputed doubled (* 2 (reactive/get clicks)))
(defmemo badge [title [suffix "!"]]
  (view/label 'value (format "~a ~a~a" title (reactive/get doubled) suffix)))
```

`defsignal` evaluates its initial value once per declaration. `defcomputed` wraps its expression in a zero-argument function. Both bind ordinary cells named after their declarations. `defmemo` uses the parameter rules of `defview`. Its body runs when mounted and must return an element. It tracks reactive reads and compares the resolved arguments, including defaults, with `equal?`. Pass changing values as arguments. A mutable variable captured from outside the body cannot invalidate the view on its own.

The view's default key is its name. For siblings, use distinct keys, for example `(view/keyed 'left (badge "Left"))` and `(view/keyed 'right (badge "Right"))`. Use `view/memo` directly to specify a custom input set. In `.moi`, shorten `(reactive/get clicks)` to `@clicks`. See [the signal counter](../examples/signals.moi).

[Sona](../examples/sona) demonstrates models, events and views in [application modules](language.md). See the [track model](../examples/sona/sona/model.moi), [event handlers](../examples/sona/sona/app.moi) and [player views](../examples/sona/sona/view.moi).

[The native comparison](../tests/animation.ss) runs both reducers and reconciles the view. [The host tests](../tests/bindings.ss) cover patterns, shadowing and expansion errors.
