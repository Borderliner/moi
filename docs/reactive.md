# Signals and computed values

Keep navigation and durable state in the app model. For a value with many readers or a small part of the screen that changes often, `(moi reactive)` provides local state and cached calculations. The same code runs in a host test without SDL.

```scheme
(import
  (chezscheme)
  (prefix (moi reactive) reactive/))

(define price (reactive/signal 4 'price))
(define quantity (reactive/signal 2 'quantity))
(define total (reactive/computed (lambda () (* (reactive/get price) (reactive/get quantity))) 'total))

(define stop
  (reactive/watch! total (lambda (new old) (printf "~a -> ~a\n" old new))))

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

Return `(view/memo key inputs build)` where you would return an element. It defers a zero-argument builder until the component is mounted. A signal read by that builder invalidates the component independently of the surrounding view.

```scheme
(import
  (chezscheme)
  (prefix (moi view) view/)
  (prefix (moi reactive) reactive/))

(define count (reactive/signal 0 'count))

(define (update heading event)
  (when (eq? (car event) 'increment) (reactive/update! count add1))
  heading)

(define (view heading)
  (view/column 'page 12 'center
    (view/label 'heading heading)
    (view/memo 'counter '()
      (lambda ()
        (view/button 'tap (format "Count ~a" (reactive/get count)) '(increment))))))

(view/run "Counter" update view)
```

The button keeps the key `counter` and the action `(increment)`. A memo boundary adds no extra layout node. Use keys unique among siblings. A move within the same parent preserves the cache. Removing the component drops it. Hot reload also clears component caches so edited code takes effect.

Use `inputs` for all model values, callbacks and other data captured by the builder that may change independently of signals. When the key, inputs and tracked reads are unchanged, the previous builder and its result stay in use. For example, pass `(list title selected?)` when both affect the component. Keep the inputs small and immutable.

Reading a signal directly in the main view tracks it at the root. Place reads inside a memoized child to limit rebuilding. Builders for mounted `view/lazy-column` rows track signals automatically. Reuse the column description or memoize the column around its item inputs to keep row computations when the rest of the model changes.

The runtime coalesces changes before the next frame and reconciles layout as needed. Siblings with unchanged descriptions and geometry keep their nodes. A changed size may still affect the surrounding layout. Custom painters run when the frame is drawn.
