# State, events and effects

A counter is a complete moi program.

```scheme
(import (chezscheme) (prefix (moi) moi:))

(define (update count event)
  (case (car event)
    [(tap) (+ count 1)]
    [else count]))

(define (view count)
  (moi:clear #x111b25)
  (moi:center 300 2 #x9bf1c9 (format "Taps  ~a" count)))

(moi:run 0 update view)
```

The runtime owns one model per app. Use a number, list or immutable record. The view draws the current model. Keep changes in `update` and derive display text from that model. You can test `(update 2 '(tap 15 32))` in Chez without opening a window. This design borrows the model, update and view split from [Elm](https://guide.elm-lang.org/architecture/) and the single source of truth from [Compose](https://developer.android.com/develop/ui/compose/state).

## Immutable models

Use `define-model` from `(moi model)`, `(moi state)` or `(moi)` when a record has several fields and updates usually replace only a few of them.

```scheme
(import (chezscheme) (prefix (moi state) moi:))

(moi:define-model planner
  [tasks '()] [day 1] [night? #f])

(define initial (make-planner))
(define tomorrow
  (planner-update initial [day (+ 1 (planner-day initial))] [night? #t]))
```

The declaration binds the record type `planner`, its predicate `planner?`, the zero-argument constructor `make-planner`, accessors such as `planner-tasks` and the syntax `planner-update`. Export those names individually from an app library as needed. Field names must be distinct identifiers. The name `update` is reserved for the generated updater.

Each construction evaluates the defaults once in declaration order. An update evaluates its source once, then its replacements once from left to right. Other fields retain their original values, including shared lists. A call with no replacements returns the source itself. An unknown or repeated field in an update fails at expansion time. Keep nested data immutable too.

## Rendering

`(moi:run initial update view)` registers the application at boot. Return the existing model from `update` for an ignored event. A new model, as determined by `eq?`, invalidates the canvas. Never mutate the existing model in place. The loop presents once after a batch and redraws on startup, resume or SDL surface changes. An idle model needs no recurring redraw. The whole canvas redraws together.

## Events

The loop calls `(update model event)` on the SDL thread. Dispatch on the first symbol of each list.

| Event | When it arrives |
| --- | --- |
| `(start)` | Once before the first frame. Schedule work here. |
| `(tap x y)` | A press inside the logical 360 × 640 canvas. |
| `(pause)` | The app enters the background. Drawing stops and moi closes the accelerometer. |
| `(resume)` | Foreground operation resumes with the previous model. |
| `(timer key dt)` | A deadline was reached. The last argument gives elapsed active seconds. |
| `(stop)` | Normal shutdown. No further frame or queued message will run. |

Process death can skip shutdown. In-memory state starts fresh on the next launch. Save important changes when they happen.

### Matching messages

Import `(prefix (moi state) moi:)` for pure model tests or `(prefix (moi) moi:)` in an application. `event-case` evaluates its input once and matches a literal tag and exact payload length. The remaining identifiers bind the payload. Unknown tags, malformed lists and incorrect lengths reach the required final `else` clause. Duplicate tags and duplicate bindings within a pattern are syntax errors.

```scheme
(define (update count event)
  (moi:event-case event
    [(increment) (+ count 1)]
    [(add amount) (+ count amount)]
    [(timer key dt) (if (eq? key 'reset) 0 count)]
    [else count]))
```

## Effects and timers

`moi:effects` evaluates the next model once, then checks each guard in source order. Only enabled effect expressions run, once each, to **construct** the list. The runtime executes those effects after committing the model. Use `#t` for an unconditional effect. An empty set of clauses returns the model and an empty list. `moi:haptic-effect` in `(moi)` defers the device call until the effect runs.

```scheme
(moi:effects next
  [saving? (moi:haptic-effect)]
  [undoable? (moi:after 'hide-undo 5)])
```

Return either one model or `(moi:with-effects next-model effect ...)`. The latter produces two values, the model and a list of effects. The loop commits the model first, then runs the effects in order. A procedure effect receives one argument, `send!`. It may call a device service and enqueue messages. Keep effects brief. Call `send!` only from the SDL thread, including moi permission callbacks.

```scheme
(define (update distance event)
  (case (car event)
    [(start) (moi:with-effects distance (moi:every 'move 1/60))]
    [(timer) (+ distance (* 50 (caddr event)))] ; 50 units per second
    [(tap) (moi:with-effects distance (moi:cancel 'move)
             (lambda (send!) (moi:haptic) (send! '(reset))))]
    [(reset) 0]
    [else distance]))
```

- `(moi:dispatch '(reset))` enqueues a custom event. Use a nonempty proper list starting with a symbol outside the six reserved tags above. Queued events run in FIFO order without reentering the current update. The loop processes at most 64 queued messages per poll so SDL input can still get through.
- `(moi:after key seconds)` schedules one event. `(moi:every key seconds)` repeats. Keys are symbols. Reusing one replaces its previous timer. `(moi:cancel key)` removes it. Intervals must be finite and at least 0.001 seconds.
- Timers measure active time. A late repeating timer sends one event with the actual elapsed time since the preceding tick or registration. Missed intervals are skipped. Use `dt` for animation and simulation. The interval requests a cadence and does not guarantee frame timing.
- Import `(prefix (moi state) moi:)` in a model library to use these effects without SDL. This lets ordinary Scheme tests exercise state changes.

## Failures

An optional fourth argument to `moi:run` receives a failure record when a callback raises. Inspect it with `moi:failure?`, `moi:failure-phase`, `moi:failure-event` and `moi:failure-condition`. Phases include `update`, `effect`, `view`, `permission`, `poll` and `present`. The event is the most recently handled message. The runtime logs the error, closes the sensor and exits with status 1. The hook is for reporting. It cannot safely resume a partially completed frame.

The 0.1 `run-app` callback pair remains available. Its draw callback still receives SDL elapsed seconds and returns a redraw interval.

## Local files

`(import (moi storage))` provides `(preferences-directory "Daybreak")`. It returns an app-specific, writable [SDL preference directory](https://wiki.libsdl.org/SDL3/SDL_GetPrefPath) with a trailing separator. Choose a stable name of 1–127 ASCII letters, digits, hyphens or underscores. Append a filename and use ordinary Chez file ports. Keep this data separate from packaged read-only assets. Handle storage failures in the app.
