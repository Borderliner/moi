# Background work

`(moi async)` runs Scheme work on Chez threads. A worker receives a progress procedure and a cancellation predicate and returns one value. Start it as an effect. Only the application thread delivers events, updates the model and draws.

```scheme
(import (chezscheme) (prefix (moi) moi:) (prefix (moi async) a:))

(define (update model event)
  (case (car event)
    [(start)
     (moi:with-effects model
       (a:perform 'count
         (lambda (progress! cancelled?)
           (let loop ([i 0])
             (cond [(cancelled?) #f]
                   [(= i 10000) i]
                   [else
                    (when (zero? (mod i 1000)) (progress! i))
                    (loop (+ i 1))])))
         5))]
    [(stop-count) (moi:with-effects model (a:cancel 'count))]
    [(worker)
     (case (caddr event)
       [(progress done) (cadddr event)]
       [else model])]
    [else model]))
```

`(a:perform key work [timeout [lane]])` accepts a timeout in seconds or `#f`. Use an immutable key. Starting another job with an equal key cancels the previous one. `a:cancel` suppresses future delivery and signals the worker. Events already in the application queue can still arrive.

| Event | Meaning |
| --- | --- |
| `(worker key progress value)` | Latest progress since the last poll |
| `(worker key done value)` | Work returned a value |
| `(worker key failed condition)` | Work raised a Scheme condition |
| `(worker key timeout #f)` | The deadline elapsed before completion |

The queue holds up to 64 jobs with four running at once. Jobs with the same non-false lane run in submission order, even when they have different keys. Time spent waiting counts toward a deadline. An application paused by the OS receives pending results after resuming.

Cancellation is cooperative. Check `cancelled?` periodically and use bounded timeouts for blocking I/O. A deadline cannot roll back external side effects. Shutdown cancels outstanding jobs and joins running threads before Chez exits. Long-running code that ignores cancellation delays shutdown.

Pass immutable data across threads. Do not call UI, graphics or device functions from a worker. Open thread-owned resources inside the work procedure and release them with `dynamic-wind` or a scoped helper.

## SQLite

Use `perform` from `(moi database)` for a worker-owned connection. Create the storage root once and reuse it.

```scheme
(db:perform 'read-notes root "folio.db" migrations
  (lambda (db progress! cancelled?)
    (db:query db "SELECT id, title FROM note WHERE folder = ?" "Travel"))
  5)
```

The worker opens the database, runs pending migrations, calls the procedure, then closes the connection even if the procedure raises an exception. Return rows or another value independent of the connection. Do not retain the handle. Requests for the same root object and filename run in order. Use different keys for operations that must all run. Reuse a key only when the latest result supersedes earlier ones.

A timeout or cancellation suppresses a late result. It cannot undo a write that SQLite has committed. Use `db:transaction` for atomic changes. Check cancellation between batches and raise an exception inside a transaction if it must roll back.

## JSON

`(moi json)` works on Scheme strings. Use `utf8->string` and `string->utf8` at the byte boundary.

```scheme
(import (chezscheme) (prefix (moi json) json:))

(define note (json:object (cons "title" "Morning") (cons "tags" '#("Home"))))
(define wire (json:stringify note))
(json:ref (json:parse wire) "title")  ; "Morning"
```

Objects keep their member order. Use `json:object?` to test for one, `json:members` to get a list of key/value pairs and `(json:ref obj key [default])` for lookup. A missing key defaults to `#f`. Choose a distinct default when a value can be false. Arrays are vectors. JSON null is `json:null-value`. Integers without a decimal point or exponent stay exact. Other numbers use finite floating point.

The codec rejects duplicate object keys, invalid escapes, unpaired surrogates, nonfinite numbers, numbers longer than 1,024 characters and values deeper than 128 levels. Parsing accepts one complete value and raises a condition on malformed input.
