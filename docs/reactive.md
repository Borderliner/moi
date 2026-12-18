# Signals and computed values

If the value should survive navigation, appear in a saved file or change in response to a business event, start with the [model and update loop](runtime.md). For an example of a local signal driving a view, see [the reading log](../examples/reading.moi).

Keep navigation and durable state in the app model. A signal is useful for a value that changes often, such as a slider position or a playback counter. In `.moi`, `clicks` is the cell and `@clicks` reads its current value. The three declarations below come from the application prelude. Import `moi/reactive` for operations such as updating the signal.

## A counter that only rebuilds its button

Run [signals.moi](../examples/signals.moi) with `moi run examples/signals.moi --target windows`. Compare it with the [model-based counter](../examples/minimal.moi).

```scheme
(import
  moi/reactive
  moi/ui
  moi/view)

(defsignal clicks 0)
(defcomputed caption (format "Clicks  ~a" @clicks))

(defevent update [heading event]
  (on (increment)
    => (reactive/update! clicks add1)
       heading)
  (else => heading))

(defmemo counter []
  (ui/button @caption (on-click '(increment))))

(defview page [heading]
  (view/column :page 12 :center
    (view/spacer :top)
    (view/label :heading heading)
    (counter)
    (view/spacer :bottom)))

(view/run "Signal counter" update page)
```

1. **Create once.** `defsignal` initializes a writable cell named `clicks`. Declaring it inside `page` would create a new cell on every rebuild.
2. **Derive a value.** `defcomputed` waits for the first read of `@caption` to format the label. The read of `@clicks` tells it when to recalculate.
3. **Read inside the button.** `defmemo` gives the button its own tracked computation. Reading `@caption` in `page` and passing the string to `counter` would subscribe the entire page.
4. **Update on an event.** The handler passes `clicks` to `reactive/update!` and returns the same heading. To reset the count, use `(reactive/set-value! clicks 0)`.

The mounted button uses the component name as its key, `:counter`. The empty argument list `[]` means the component needs no model inputs. If the label also depends on a changing `unit` string, declare `(defmemo counter [unit] ...)` and call `(counter unit)`. A change to that argument also refreshes the button.

## Which API should I reach for?

| Need | API | What changes |
| --- | --- | --- |
| Store a local value | `defsignal` | Readers are notified when the value changes. |
| Derive a reusable value | `defcomputed` | The calculation runs on demand and tracks its own reads. |
| Reuse one mounted part of a view | `defmemo` | The builder tracks signal reads and compares the arguments. |
| Read once without subscribing | `reactive/peek` | The read creates no dependency. |

Use `defview` by default. Choose `defmemo` when a subtree benefits from an independent subscription. [Reading Log](../examples/reading.moi) reads its theme at the root and its page or minute count inside the progress panel. When the `mode` argument changes, the panel starts tracking the other signal.

## Derived values and batching

```scheme
(import
  moi/reactive)

(defsignal price 4)
(defsignal quantity 2)
(defcomputed total (* @price @quantity))

(def stop
  (reactive/watch! total (fn [new old] (printf "~a -> ~a\n" old new))))

(reactive/batch
  (reactive/set-value! price 5)
  (reactive/update! quantity add1))  ; prints 8 -> 15 once
(stop)
```

Both declarations name the cell after the binding for inspection. For a dynamically created cell, call `(reactive/signal 4 :price)` or `(reactive/computed (fn [] (* @price @quantity)) :total)` directly. Use `reactive/signal?` and `reactive/computed?` to distinguish them.

- `reactive/get` records the inputs a calculation actually reads. Repeated reads count once, in first-read order. A successful evaluation replaces the previous dependencies, even when a large branch shrinks to a single input. A failed evaluation leaves the last successful set intact. `reactive/peek` reads the current value without subscribing to it.
- Computations run on demand. A computation that produces an equal result lets its consumers reuse their previous result. Keep computations free of side effects. Reading a cycle or writing a signal during computation raises a condition.
- `reactive/set-value!` replaces a signal’s value. `reactive/update!` applies a procedure to the current value. Treat stored data as immutable. Mutating a vector in place bypasses change detection.
- `reactive/batch` defers notifications through nested updates. Reads inside a batch already see the latest writes. A batch does not roll back changes if its body raises a condition.
- `reactive/watch!` takes a cell and a callback accepting the new and previous values. The callback runs synchronously on changes. Call the returned procedure to unsubscribe when the owner goes away. Avoid cycles between watchers.

Cells belong to their creating thread. In a UI app, update them from the application thread. Pass ordinary values into a [worker](async.md) and handle its result in the update procedure.

`reactive/dependencies` returns the cells read during the last successful evaluation. `reactive/describe` returns an association list with the cell’s ID, name, kind, version, evaluation count, measured microseconds and input IDs. Inspection neither reads the stored value nor forces a calculation. Use [the live inspector](development.md#repl-and-inspector) to see the graph, build counts and time spent in each mounted component.

## Memoized UI

Each `defmemo` declaration uses its name as the default key and compares its arguments with `equal?`. Give repeated siblings distinct keys with `view/keyed` or `ui/each`. For example, `(view/keyed :left (counter))` and `(view/keyed :right (counter))` give two buttons separate caches. Both still read the same `clicks` cell. To choose the exact inputs yourself, use `view/memo`.

`(view/memo key inputs build)` returns a deferred element. The mounted tree calls the zero-argument `build` procedure to produce one element. The memo boundary adds no extra layout node. Use keys unique among siblings. A move within the same parent preserves the cache. Removing the component drops it. Hot reload also clears component caches so edited code takes effect.

Use `inputs` for all model values, callbacks and other data captured by the builder that may change independently of signals. When the key, inputs and tracked reads are unchanged, the previous builder and its result stay in use. For example, pass `(list title selected?)` when both affect the component. Keep the inputs small and immutable.

Reading a signal directly in the main view tracks it at the root. Place reads inside a memoized child to limit rebuilding. Builders for mounted `view/lazy-column` rows track signals automatically. Reuse the column description or memoize the column around its item inputs to keep row computations when the rest of the model changes.

The runtime coalesces changes before the next frame and reconciles layout as needed. Siblings with unchanged descriptions and geometry keep their nodes. A changed size may still affect the surrounding layout. Custom painters run when the frame is drawn.
