# Signals and computed values

Keep navigation and durable state in the app model. A signal is useful for a value that changes often, such as a slider position or a playback counter. Import `moi/reactive`, create the signal once and read it inside the smallest part of the view that needs it.

## A counter that only rebuilds its button

Run [signals.moi](../examples/signals.moi) with `moi run examples/signals.moi --target windows`. Compare it with the [model-based counter](../examples/minimal.moi).

```scheme
(import
  moi/reactive
  moi/view)

(def clicks (reactive/signal 0 :clicks))

(defevent update [heading event]
  [(increment) (reactive/update! clicks add1) heading]
  [else heading])

(defview page [heading]
  (view/column :page 12 :center
    (view/spacer :top)
    (view/label :heading heading)
    (view/memo :counter '()
      (fn []
        (view/button :tap (format "Clicks  ~a" (reactive/get clicks)) '(increment))))
    (view/spacer :bottom)))

(view/run "Signal counter" update page)
```

1. **Create once.** `(reactive/signal 0 :clicks)` holds the initial value `0`. The optional name `:clicks` identifies the signal in the inspector. Creating it inside `page` would create a new cell on every rebuild.
2. **Update on an event.** The handler calls `reactive/update!` and returns the same heading. To reset the value directly, use `(reactive/set-value! clicks 0)`.
3. **Read inside the builder.** `reactive/get` subscribes the computation currently running. Inside `view/memo`, that computation builds the button. Reading the value in `page` before calling `view/memo` would subscribe the entire page instead.

The visible button uses the outer key `:counter`. The key stays stable across taps. The empty list `'()` means the builder captures no changing model values. If it also uses a changing `unit` string, pass `unit` as the second argument. A later model update can then refresh that part of the label too.

## Which API should I reach for?

| Need | API | What changes |
| --- | --- | --- |
| Store a local value | `reactive/signal` | Readers are notified when the value changes. |
| Derive a reusable value | `reactive/computed` | The calculation runs on demand and tracks its own reads. |
| Reuse one mounted part of a view | `view/memo` | The builder tracks signal reads and compares its explicit inputs. |
| Read once without subscribing | `reactive/peek` | The read creates no dependency. |

`defview` defines a component function. Calling a function alone doesn't create an independent subscription. `view/memo` gives its result a place in the mounted tree. For a real example, [Reading Log](../examples/reading.moi) reads its theme at the root and its page or minute count inside the progress panel.

## Derived values and batching

```scheme
(import
  moi/reactive)

(def price (reactive/signal 4 :price))
(def quantity (reactive/signal 2 :quantity))
(def total
  (reactive/computed
    (fn [] (* (reactive/get price) (reactive/get quantity)))
    :total))

(def stop
  (reactive/watch! total (fn [new old] (printf "~a -> ~a\n" old new))))

(reactive/batch
  (reactive/set-value! price 5)
  (reactive/update! quantity add1))  ; prints 8 -> 15 once
(stop)
```

A signal owns a value. A computed value owns a zero-argument procedure. Both accept an optional name for inspection. Use `reactive/signal?` and `reactive/computed?` to distinguish them.

- `reactive/get` records the inputs a calculation actually reads. Choosing a different branch replaces the previous dependencies. `reactive/peek` reads the current value without subscribing to it.
- Computations run on demand. A computation that produces an equal result lets its consumers reuse their previous result. Keep computations free of side effects. Reading a cycle or writing a signal during computation raises a condition.
- `reactive/set-value!` replaces a signal’s value. `reactive/update!` applies a procedure to the current value. Treat stored data as immutable. Mutating a vector in place bypasses change detection.
- `reactive/batch` defers notifications through nested updates. Reads inside a batch already see the latest writes. A batch does not roll back changes if its body raises a condition.
- `reactive/watch!` takes a cell and a callback accepting the new and previous values. The callback runs synchronously on changes. Call the returned procedure to unsubscribe when the owner goes away. Avoid cycles between watchers.

Cells belong to their creating thread. In a UI app, update them from the application thread. Pass ordinary values into a [worker](async.md) and handle its result in the update procedure.

`reactive/dependencies` returns the cells read during the last successful evaluation. `reactive/describe` returns an association list with the cell’s ID, name, kind, version, evaluation count, measured microseconds and input IDs. Inspection neither reads the stored value nor forces a calculation. Use [the live inspector](development.md#repl-and-inspector) to see the graph, build counts and time spent in each mounted component.

## Memoized UI

`(view/memo key inputs build)` returns a deferred element. The mounted tree calls the zero-argument `build` procedure to produce one element. The memo boundary adds no extra layout node. Use keys unique among siblings. A move within the same parent preserves the cache. Removing the component drops it. Hot reload also clears component caches so edited code takes effect.

Use `inputs` for all model values, callbacks and other data captured by the builder that may change independently of signals. When the key, inputs and tracked reads are unchanged, the previous builder and its result stay in use. For example, pass `(list title selected?)` when both affect the component. Keep the inputs small and immutable.

Reading a signal directly in the main view tracks it at the root. Place reads inside a memoized child to limit rebuilding. Builders for mounted `view/lazy-column` rows track signals automatically. Reuse the column description or memoize the column around its item inputs to keep row computations when the rest of the model changes.

The runtime coalesces changes before the next frame and reconciles layout as needed. Siblings with unchanged descriptions and geometry keep their nodes. A changed size may still affect the surrounding layout. Custom painters run when the frame is drawn.
