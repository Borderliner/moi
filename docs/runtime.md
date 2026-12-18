# State, events and effects

This complete `.moi` program uses the drawing loop directly. For interactive controls, start with the [declarative counter](../README.md#a-counter-in-moi) and `view/run`.

```scheme
(import moi)

(defevent update [count event]
  (on (tap x y)
    => (+ count 1))
  (else => count))

(defn draw [count]
  (moi/clear #x111b25)
  (moi/center 300 2 #x9bf1c9 (format "Taps  ~a" count)))

(moi/run 0 update draw)
```

The runtime owns one model per app. Use a number, list or immutable record. The view draws the current model. Keep changes in `update` and derive display text from that model. You can test `(update 2 '(tap 15 32))` in Chez without opening a window. This design borrows the model, update and view split from [Elm](https://guide.elm-lang.org/architecture/) and the single source of truth from [Compose](https://developer.android.com/develop/ui/compose/state).

## Immutable models

Use `defstruct` in a `.moi` program when a record has defaults and updates usually replace only a few fields. The corresponding macro in an ordinary Scheme library is `define-model` from `(moi model)`.

```scheme
(import)

(defstruct planner [tasks '()] [day 1] [night? #f])
(def initial (planner-new))
(def tomorrow
  (planner-update initial [day (+ 1 initial.day)] [night? #t]))
```

The declaration binds the record type `planner`, its predicate `planner?`, the positional constructor `planner`, the named constructor `planner-new`, accessors such as `planner-tasks` and the syntax `planner-update`. Export those names individually from an app library as needed. Field names must be distinct identifiers. The field names `new` and `update` are reserved.

Named construction evaluates supplied values once in written order, then omitted defaults in declaration order. An update evaluates its source once, then its replacements once from left to right. Other fields retain their original values, including shared lists. A call with no replacements returns the source itself. An unknown or repeated field in an update fails at expansion time. Keep nested data immutable too.

## Rendering

`(moi/run initial update view)` registers the application at boot. Return the existing model from `update` for an ignored event. A new model, as determined by `eq?`, invalidates the canvas. Never mutate the existing model in place. The loop presents once after a batch and redraws on startup, resume or SDL surface changes. An idle model needs no recurring redraw. The whole canvas redraws together.

While idle, the loop waits for SDL input or the next timer or animation deadline, up to 500 ms. Android deep links also wake the loop. Gamepad builds limit this wait to 100 ms. Pending worker jobs, permission requests, native plugins and live development retain a 12 ms polling ceiling for work that arrives outside SDL. These are maximum requested waits. The OS may schedule a thread later.

## Events

The loop calls `(update model event)` on the SDL thread. Dispatch on the first symbol of each list.

| Event | When it arrives |
| --- | --- |
| `(start)` | Once before the first frame. Schedule work here. |
| `(tap x y)` | A press in logical canvas coordinates. UI apps route input to controls, which send their own messages. |
| `(pause)` | The app enters the background. Drawing stops. moi releases the camera, gamepads and sensors. |
| `(resume)` | Foreground operation resumes with the previous model. Android also repaints when the window is restored, shown or regains focus, even if the model and surface size stayed the same. |
| `(timer key dt)` | A deadline was reached. The last argument gives elapsed active seconds. |
| `(stop)` | Normal shutdown. No further frame or queued message will run. Use [async/flush](async.md#finishing-a-write-on-exit) to finish an essential write. |

Process death can skip shutdown. In-memory state starts fresh on the next launch. Save important changes when they happen.

### Building messages

Use `(state/event-fn :field 2)` for a control that supplies one value. Calling that procedure with `"Tea"` produces `(field 2 "Tea")`. Fixed arguments are captured when the procedure is created. Use `fn` when they must be recalculated each time.

For numeric controls, `(layout/clamp value low high)` limits the value to the inclusive interval. Reversed bounds raise an assertion.

## Matching messages

Each `on` matches an event tag and its payload. The first matching pattern with a true guard wins. Write `when` only when a condition is needed. After `=>`, expressions run in order and the last one returns the next state or the state and effects. Unknown or malformed events reach `(else => fallback)`.

Match symbols with `:name`, bind names directly and discard values with `_`. Duplicate bindings and patterns hidden by broader unguarded clauses are errors. Scheme libraries can use [the lower-level `event-case`](syntax.md#one-reducer-two-spellings). See [matching values](language.md#match-a-value).

```scheme
(defevent update [count event]
  (on (increment)
    => (+ count 1))
  (on (add amount)
    => (+ count amount))
  (on (timer :reset _)
    => 0)
  (on (worker :count :done (list id n))
    when (positive? id)
    => n)
  (else => count))
```

## Effects and timers

`moi/effects` evaluates the next model once, then checks each guard in source order. Only enabled effect expressions run, once each, to **construct** the list. The runtime executes those effects after committing the model. Use `#t` for an unconditional effect. An empty set of clauses returns the model and an empty list. `moi/haptic-effect` in `(moi)` defers the device call until the effect runs.

```scheme
(moi/effects next
  [saving? (moi/haptic-effect)]
  [undoable? (moi/after 'hide-undo 5)])
```

Return either one model or `(moi/with-effects next-model effect ...)`. The latter produces two values, the model and a list of effects. The loop commits the model first, then runs the effects in order. A procedure effect receives one argument, `send!`. It may call a device service and enqueue messages. Keep effects brief. Call `send!` only from the SDL thread, including moi permission callbacks.

```scheme
(defevent update [distance event]
  (on (start)
    => (moi/with-effects distance (moi/every 'move 1/60)))
  (on (timer :move dt)
    => (+ distance (* 50 dt)))
  (on (tap _ _)
    => (moi/with-effects distance (moi/cancel 'move)
         (moi/haptic-effect) (moi/dispatch '(reset))))
  (on (reset)
    => 0)
  (else => distance))
```

- `(moi/dispatch '(reset))` enqueues a custom event. Use a nonempty proper list starting with a symbol outside the six reserved tags above. Queued events run in FIFO order without reentering the current update. The loop processes at most 64 queued messages per poll so SDL input can still get through.
- `(moi/after key seconds)` schedules one event. `(moi/every key seconds)` repeats. Keys are symbols. Reusing one replaces its previous timer. `(moi/cancel key)` removes it. Intervals must be finite and at least 0.001 seconds.
- Timers measure active time. A late repeating timer sends one event with the actual elapsed time since the preceding tick or registration. Missed intervals are skipped. Use `dt` for animation and simulation. The interval requests a cadence and does not guarantee frame timing.
- Import `moi/state:moi` in a model library to use these effects without SDL. This lets ordinary Scheme tests exercise state changes.

### Composing updates

Use `moi/extend-effects` with `(import moi)` or `state/extend-effects` with `(import moi/state)` when another reducer may already have scheduled work. For example, a rename can start a save and the enclosing view can also reset a timer.

The outer update can add a draft timer only when the returned model has unsaved changes. This fragment assumes the application defines `rename-note` and `dirty?`.

```scheme
(moi/extend-effects [next (rename-note model event)]
  (moi/effects next
    [(dirty? next) (moi/after 'draft .35)]))
```

Each stage runs once and can return a model alone or a model and a list of effects. The loop commits only the final model. It runs the first stage’s effects before the body’s effects. A later timer with the same key replaces the earlier one.

## Failures

An optional fourth argument to `moi/run` receives a failure record when a callback raises. Inspect it with `moi/failure?`, `moi/failure-phase`, `moi/failure-event` and `moi/failure-condition`. Phases include `update`, `effect`, `view`, `permission`, `poll` and `present`. The event is the most recently handled message. The runtime logs the error, closes the sensors and exits with status 1. When a subscription cleanup raises at shutdown, the loop finishes cleanup and reports the `cleanup` phase with the `stop` event. If another callback already failed, that first failure stays primary and cleanup errors are logged separately. The hook is for reporting. It cannot safely resume a partially completed frame.

## Local files

`(import (moi storage))` provides `(preferences-directory "Daybreak")`. It returns an app-specific, writable [SDL preference directory](https://wiki.libsdl.org/SDL3/SDL_GetPrefPath) with a trailing separator. Choose a stable name of 1–127 ASCII letters, digits, hyphens or underscores. Append a filename and use ordinary Chez file ports. Keep this data separate from packaged read-only assets. Handle storage failures in the app.

Use [`moi/files`](services.md#app-files) for relative paths, directories and atomic file replacement. For structured data, [`moi/database`](services.md#sqlite-databases) provides SQLite queries, migrations and typed records.

## Public libraries

Use `moi/ui` for controls with named properties and `moi/view` for the application loop, layout and positional constructors. Both produce the same elements. Libraries under `(moi private …)` are internal.

| Import | Purpose | Example |
| --- | --- | --- |
| `(moi syntax)` | [Opt-in definitions, destructuring, pipelines and views](syntax.md) | [Equivalent reducers](../tests/animation.ss) |
| `moi/state` | Pure [model updates](#immutable-models), [event matching](#matching-messages), [timers and effects](#effects-and-timers) | [Starter model](../tools/starter/app/model.moi) |
| `moi/async` | [Conditional workers](async.md#conditional-work), cancellation, deadlines and progress | [Characters](../examples/characters/characters/model.moi) |
| `moi-playback:playback`, `moi-mpv:mpv` | [Platform playback](services.md#audio-and-video) and an [optional libmpv backend](services.md#optional-movie-codecs) | [Sona](../examples/sona) |
| `moi/reactive` | [Signals and memoized readers](reactive.md) | [Signals](../examples/signals.moi) |
| `moi/controls` | [Interactive controls](controls.md) | [Reading log](../examples/reading.moi) |
| `moi/navigation`, `moi/navigation/ui` | [Navigation stacks, modals and Back](navigation.md) | [Folio](../examples/folio/) |
| `moi/documents`, `moi/window`, `moi/display` | [Pickers](documents.md), [windows and monitors](windows.md) | [Tally](../examples/tally/) |
| `moi/http`, `moi/websocket`, `moi/json` | [Networking and data](async.md) | [HTTP](async.md#http-and-https) |
| `moi/notifications`, `moi/share`, `moi/menus` | [Integration with the OS](integration.md) | [Desktop menus](integration.md#desktop-menus) |
| `moi/media-session` | [Android media controls](media-session.md) | [Sona](../examples/sona/) |
| `moi-channels:channels` | [Tasks and messaging](async.md#watching-an-event-source) | [Relay](../examples/relay/) |
| `moi-sound:sound` | [Sound effects](libraries.md#short-sound-effects) | [Daybreak](../examples/daybreak/) |
| `moi` | Application loop, state helpers, drawing, logging and basic device access | [Daybreak entry point](../examples/daybreak/main.moi) |
| `moi/ui` | [Declarative controls](views.md) with named properties, including `ui/card`, `ui/text` and `ui/button`. | [Task card](../examples/tasks/tasks/card.moi) |
| `moi/view`, `moi/view/tree` | [Layout, positional controls and the application loop](ui.md#modifiers-components-and-lists). The tree library supports headless tests. | [Keyed task rows](../examples/daybreak/day/agenda.moi) |
| `moi/layout`, `moi/canvas` | [Geometry](layout.md), assets, text, paths and [scoped drawing](canvas.md#scoped-drawing) with `canvas/with` | [Daybreak sky](../examples/daybreak/day/sky.moi) |
| `moi/theme`, `moi/motion` | [Theme inheritance](themes.md), [tweens and springs](motion.md) | [Theme studio](../examples/themes.moi) |
| `moi/files`, `moi/storage`, `moi/database` | [Persistence](services.md) in the app’s writable directory | [SQLite tests](../tests/services/database.ss) |
| `moi/system` | [Platform and native module queries](capabilities.md) | [Capability tests](../tests/capabilities.ss) |
| `moi/device`, `moi/android` | [Sensors, battery and haptics](services.md#sensors-power-and-haptics), Android permissions | [Permission fixture](../tests/permission.ss) |
| `moi/camera`, `moi/clipboard`, `moi/gamepad` | [Camera preview](services.md#camera), [clipboard and controller input](services.md#clipboard-and-controllers) | [Capture a photo](../examples/camera.moi) |

### Choosing a helper

[Sona](../examples/sona) uses the same state and view libraries as [Daybreak](../examples/daybreak) and [Characters](../examples/characters). The following choices also apply to projects that never play media.

| Need | Use | Keep in your app |
| --- | --- | --- |
| Add timers after a nested update | [`extend-effects`](#composing-updates) preserves existing effects. Use `effects` directly for a single stage. | Timer keys, intervals and when playback needs polling |
| Replace or cancel a preview | [`perform-when`](async.md#conditional-work) chooses between `perform` and `cancel` using one key. | What to load, the deadline and how to display stale content during exit |
| Slide a custom sheet or toolbar | [`view/slide`](motion.md#sliding-a-panel) combines entry, retargeting and input exclusion. Use [modal controls](controls.md) for standard dialogs. | Geometry, scrim, Back policy and the lifetime of outgoing content |
| Scroll a long label | [`view/marquee`](motion.md#scrolling-a-title) uses the paint clock only while text overflows and motion is allowed. | Measurement, clipping, typography and the reduced-motion fallback |
| Interpret pointer gestures | Match [`view/gestures` messages](ui.md#pointer-gestures-and-tests) with `defevent`. | Double-tap timing, drag thresholds and the action assigned to each region |

[Packages](libraries.md) can provide Scheme libraries and optional native plugins. Importing the helpers above does not select a media backend. A project that imports `moi-playback:playback` gets platform playback on Windows and Android. Linux requires a playback provider. Run `moi add moi-mpv` and import `moi-mpv:mpv` to include libmpv.

### Core procedures

The following procedures are exported by [`(moi)`](../scheme/moi.sls). The drawing functions are also available from `(moi draw)`. The default canvas uses 360 × 640 logical units. Use [responsive mode](canvas.md) for variable window sizes.

| Procedure | Contract |
| --- | --- |
| `(run initial update view [on-error])` | Own the model, deliver events and redraw on change. |
| `(run-app draw tap)` | Call `(draw elapsed-seconds)` for a frame and `(tap x y)` for a press. The draw callback returns the redraw interval in seconds. |
| `(clear rgb)`, `(rect x y width height rgb)` | Clear the canvas or fill a rectangle using a packed RGB integer. |
| `(text x y scale rgb label)`, `(center y scale rgb label)` | Draw ASCII text at a position or center it on the default canvas. For Unicode use [canvas labels](canvas.md#unicode-labels). |
| `(seconds)`, `(log-line message)` | Read elapsed seconds or send a string to the application log. |
| `(battery)`, `(accelerometer)` | Read the battery percentage or a three-axis acceleration vector in m/s². Unavailable readings return `#f`. |
| `(close-sensor)` | Release the accelerometer and gyroscope. Import `moi/device` for `gyroscope` readings. |
| `(haptic)`, `(haptic-effect)` | Request Android tap feedback immediately or return an effect to run after committing the model. |

Use [moi/permissions](system.md#request-camera-access) for a portable camera permission check, callback or event effect.

Import `(prefix (moi android) android:)` separately for `(android:request-permission name callback)`. The callback receives `granted`, `denied`, `busy` or `unavailable`. A second request while one is pending reports `busy`. Declare required Android permissions in the app manifest. The [camera module](services.md#camera) handles its own declaration and request. The mascot requires no runtime permissions.

For compatibility, the [compiler](../tools/compile.ss) imports the original unqualified names for scripts without an initial `import`. Use explicit imports when moving a script into a project.

### Dispatch pressure

The application queue holds 1,024 pending events and processes up to 64 per pass. In a custom effect, `send!` returns `#t` when accepted and `#f` on overflow or after stop. A full queue rejects the newest dispatch and logs once per overload. At capacity, the first slot freed in a pass goes to a rotating producer before the next handler can refill it. Accepted events retain FIFO order. Use a bounded producer buffer and `async/watch` for sustained streams.
