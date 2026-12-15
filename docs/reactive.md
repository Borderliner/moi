# Signals and computed values

Keep navigation and durable state in the app model. For a value with many readers or a small part of the screen that changes often, `(moi reactive)` provides local state and cached calculations. The same code runs in a host test without SDL.

```scheme
(import
  (chezscheme)
  (prefix (moi reactive) r:))

(define price (r:signal 4 'price))
(define quantity (r:signal 2 'quantity))
(define total (r:computed (lambda () (* (r:get price) (r:get quantity))) 'total))

(define stop
  (r:watch! total (lambda (new old) (printf "~a -> ~a\n" old new))))

(r:batch
  (r:set-value! price 5)
  (r:update! quantity add1))  ; prints 8 -> 15 once
(stop)
```

A signal owns a value. A computed value owns a zero-argument procedure. Both accept an optional name for inspection. Use `r:signal?` and `r:computed?` to distinguish them.

- `r:get` records the inputs a calculation actually reads. Choosing a different branch replaces the previous dependencies. `r:peek` reads the current value without subscribing to it.
- Computations run on demand. A computation that produces an equal result lets its consumers reuse their previous result. Keep computations free of side effects. Reading a cycle or writing a signal during computation raises a condition.
- `r:set-value!` replaces a signal’s value. `r:update!` applies a procedure to the current value. Treat stored data as immutable. Mutating a vector in place bypasses change detection.
- `r:batch` defers notifications through nested updates. Reads inside a batch already see the latest writes. A batch does not roll back changes if its body raises a condition.
- `r:watch!` takes a cell and a callback accepting the new and previous values. The callback runs synchronously on changes. Call the returned procedure to unsubscribe when the owner goes away. Avoid cycles between watchers.

Cells belong to their creating thread. In a UI app, update them from the application thread. Pass ordinary values into a [worker](async.md) and handle its result in the update procedure.

`r:dependencies` returns the cells read during the last successful evaluation. `r:describe` returns an association list with the cell’s ID, name, kind, version, evaluation count, measured microseconds and input IDs. Inspection neither reads the stored value nor forces a calculation. Use [the live inspector](development.md#repl-and-inspector) to see the graph, build counts and time spent in each mounted component.

## Memoized UI

Return `(container/memo key inputs build)` where you would return an element. It defers a zero-argument builder until the component is mounted. A signal read by that builder invalidates the component independently of the surrounding view.

```scheme
(import
  (chezscheme)
  (prefix (moi container) container/)
  (prefix (moi reactive) r:))

(define count (r:signal 0 'count))

(define (update heading event)
  (when (eq? (car event) 'increment) (r:update! count add1))
  heading)

(define (view heading)
  (container/column 'page 12 'center
    (container/label 'heading heading)
    (container/memo 'counter '()
      (lambda ()
        (container/button 'tap (format "Count ~a" (r:get count)) '(increment))))))

(container/run "Counter" update view)
```

The button keeps the key `counter` and the action `(increment)`. A memo boundary adds no extra layout node. Use keys unique among siblings. A move within the same parent preserves the cache. Removing the component drops it. Hot reload also clears component caches so edited code takes effect.

Use `inputs` for all model values, callbacks and other data captured by the builder that may change independently of signals. When the key, inputs and tracked reads are unchanged, the previous builder and its result stay in use. For example, pass `(list title selected?)` when both affect the component. Keep the inputs small and immutable.

Reading a signal directly in the main view tracks it at the root. Place reads inside a memoized child to limit rebuilding. Builders for mounted `container/lazy-column` rows track signals automatically. Reuse the column description or memoize the column around its item inputs to keep row computations when the rest of the model changes.

The runtime coalesces changes before the next frame and reconciles layout as needed. Siblings with unchanged descriptions and geometry keep their nodes. A changed size may still affect the surrounding layout. Custom painters run when the frame is drawn.
