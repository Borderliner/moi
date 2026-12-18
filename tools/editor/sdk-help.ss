(document! "build"
 '((flavor (()) "Read the distribution selected by --flavor when this application was compiled."
    "A string, or #f for a base build." "(@)")
   (app-version (()) "Read the project version after flavor selection. Independent of Android versionCode."
    "A SemVer string or #f without an explicit project version." "(@)")
   (sdk-version (()) "Read the version of moi used to compile this application, including an SDK pin."
    "The SDK version string or #f outside a CLI build." "(@)")
   (setting (("name")) "Look up a public client setting by string name. Values ship with the application."
    "The configured string or #f if absent." "(@ \"channel\")")))

;; Layout and animation helpers often occur alongside UI constructors.
(document! "layout"
 '((clamp (("value" "low" "high")) "Limit a value to an inclusive interval. Reversed bounds raise an assertion."
    "The nearest value inside the interval." "(@ width 320 720)")
   (bounds (("left" "top" "width" "height")) "Position a rectangle by its top-left corner. Width and height must be nonnegative."
    "A rectangle in logical units." "(@ 0 0 360 640)")
   (bounds? (("value")) "Test whether a value is a layout rectangle." "A boolean." "(@ area)")
   (x (("bounds")) "Read the rectangle's left edge." "An x coordinate." "(@ area)")
   (y (("bounds")) "Read the rectangle's top edge." "A y coordinate." "(@ area)")
   (width (("bounds")) "Read the rectangle's horizontal extent." "A nonnegative length." "(@ area)")
   (height (("bounds")) "Read the rectangle's vertical extent." "A nonnegative length." "(@ area)")
   (inset (("bounds" "padding") ("bounds" "left" "top" "right" "bottom")) "Shrink a rectangle by one padding value or by left, top, right and bottom amounts. All amounts must be nonnegative."
    "The remaining rectangle, clamped to zero size if needed." "(@ area 16 8 16 8)")
   (contains? (("bounds" "x" "y")) "Test a point against a rectangle. The left and top edges count as inside. The right and bottom edges are excluded."
    "A boolean." "(@ area pointer-x pointer-y)")
   (item (("key" "width" "height")) "Give a layout child a unique key. For each dimension use a length, a flex constraint or `#f` to share space equally."
    "An item for a layout calculation." "(@ :title (%flex 1) 48)")
   (flex "Distribute available space by positive weight. Optional limits set a nonnegative minimum and a maximum. Use `#f` for no maximum."
    "A dimension constraint for an item or UI size." "(@ 1 0 520)")
   (row (("bounds" "gap" "align" "children ...")) "Arrange items horizontally in a rectangle with a nonnegative gap. Align vertically with `:start`, `:center` or `:end`."
    "A layout indexed by child key." "(@ area 8 :center (%item :icon 24 24) (%item :title #f 40))")
   (column (("bounds" "gap" "align" "children ...")) "Arrange items vertically in a rectangle with a nonnegative gap. Use `:start`, `:center` or `:end` for horizontal alignment."
    "A layout indexed by child key." "(@ area 12 :start (%item :title #f 48) (%item :body #f #f))")
   (stack (("bounds" "horizontal" "vertical" "children ...")) "Layer items back to front. Choose `:start`, `:center` or `:end` for each axis."
    "A layout indexed by child key." "(@ area :center :center photo badge)")
   (grid (("bounds" "columns" "gap" "direction" "children ...")) "Place items in equal cells. Use a positive column count, nonnegative gap and `:ltr`, `:rtl` or `:auto` direction. Gaps shrink on each axis as needed. A cell can reach zero size."
    "A layout indexed by child key." "(@ area 2 12 :ltr first second)")
   (bounds-of "Look up a child's position and size by key. Large layouts index keys, including during interpolation." "A rectangle or `#f` for an unknown key." "(@ layout :title)")
   (hit-test "Find the last item containing the point, so the topmost overlapping item wins."
    "The child's key or `#f` if the point misses every item." "(@ layout 120 80)")
   (interpolate (("from" "to" "progress")) "Blend matching rectangles from one layout to another. Progress runs from 0 to 1. New items use their destination geometry."
    "A layout with the destination keys." "(@ before after 0.5)")))

(document! "private/motion-data"
 '((curve? (("value")) "Test whether a value is a spring or tween curve." "A boolean." "(@ easing)")))

(document! "motion"
 '((spring "Choose a frequency in hertz and a damping ratio. The defaults are 3 and 0.75. Smaller damping allows more bounce. Try `,motion spring 4 0.72` on a selected track in the development REPL."
    "A spring curve." "(@ 3.4 0.7)")
   (tween "Set a duration in seconds. Easing defaults to `:ease-in-out`. You can also use `:linear`, `:ease-in` or `:ease-out`. Preview a selected track with `,motion tween 0.2 ease-out` in the development REPL."
    "A timed curve." "(@ 0.2 :ease-out)")
   (at "Start an animation track at a numeric value." "A stationary track with zero velocity." "(@ 0)")
   (retarget (("track" "goal" "curve") ("track" "goal" "curve" "speed")) "Move a track toward a new goal. A spring carries the current velocity unless you supply a speed. Use `#f` as the curve to snap."
    "A new or unchanged track." "(@ slide 1 (%spring))")
   (advance (("track" "seconds")) "Sample a track after a nonnegative time step in seconds. Keep the returned track for the next frame."
    "The advanced track." "(@ slide (/ 1 60))")
   (finish (("track")) "Jump to the target immediately." "A stationary track at the goal." "(@ slide)")
   (moving? (("track")) "Test whether the track still needs updates." "A boolean." "(@ slide)")
   (value (("track")) "Read the track's current position." "A number." "(@ slide)")
   (target (("track")) "Read the track's destination." "A number." "(@ slide)")
   (velocity (("track")) "Read the track's current rate of change." "A signed speed in units per second." "(@ slide)")
   (marquee-offset "Scroll overflowing content back and forth using elapsed seconds. The default speed is 43 units per second with a 1.45 second hold at each end."
    "A distance between zero and the overflow, or zero when content fits." "(@ (- title-width available) elapsed 48 1)")))

(document! "theme"
 '((theme? (("value")) "Test whether a value is a theme." "A boolean." "(@ palette)")
   (day "Use the built-in light palette." "A theme value." "(view/themed @ page)")
   (night "Use the built-in dark palette." "A theme value." "(view/themed @ page)")
   (high-contrast "Use the built-in high contrast palette." "A theme value." "(view/themed @ page)")
   (derive "Override existing tokens with lists of group, key and value. Later changes take precedence."
    "A theme that leaves the base unchanged." "(@ %day '(color accent #x08735b) '(space md 14))")
   (color "Look up a palette key such as `:background`, `:text` or `:accent`." "An RGB integer." "(@ %night :accent)")
   (type-size "Resolve `:caption`, `:body`, `:control`, `:title` or `:display`." "A font size." "(@ %day :title)")
   (font "Look up the theme's font family." "An asset path or `#f` for the default font." "(@ %day)")
   (space "Resolve a spacing token such as `:xs`, `:sm`, `:md`, `:lg` or `:xl`." "A length in logical units." "(@ %day :md)")
   (radius "Resolve a corner token such as `:mark`, `:control`, `:panel` or `:pill`." "A corner radius." "(@ %day :panel)")
   (motion "Look up a theme curve by name. Built-in keys are `:quick`, `:move` and `:bounce`." "An animation curve." "(@ %day :quick)")
   (contrast-ratio (("foreground" "background")) "Compare the relative luminance of two RGB integers." "A ratio from 1 to 21." "(@ #xffffff #x222222)")
   (contrast-issues "Check the theme's foreground and background pairs against the built-in contrast thresholds."
    "A list of failing token pairs, empty if all checks pass." "(@ %day)")
   (glass-opacity "Pass renderer acceleration and permission for transparency. The theme checks legibility against varying backdrops."
    "A tint opacity, falling back to 1 for a solid surface." "(@ %day accelerated? allow-glass?)")))

(document! "private/reactive"
 '((signal "Create a writable cell once outside the view. Give it an optional inspector name. Update it in an event handler. Read it inside a view/memo builder to rebuild just that component."
    "A signal owned by the current thread." "(def clicks (@ 0 :clicks))\n(%update! clicks add1)\n(%get clicks)  ; 1")
   (computed "Derive a value with a zero-argument function. Read inputs with `get`. The cached result is refreshed on demand when its inputs change."
    "A read-only computed cell." "(def twice (@ (fn [] (* 2 (%get count))) :twice))")
   (signal? (("value")) "Test whether the value is a writable signal." "A boolean." "(@ count)")
   (computed? (("value")) "Test whether the value is a computed cell." "A boolean." "(@ twice)")
   (get (("cell")) "Subscribe the current computation to a signal or computed cell. In the root view this tracks the whole view. Inside view/memo it tracks that subtree. Use peek for an untracked read." "The cell's current value." "(@ clicks)")
   (peek (("cell")) "Read a cell without adding a dependency to the enclosing computation." "The cell's current value." "(@ count)")
   (set-value! (("signal" "value")) "Write to a signal. Equal values do not trigger watchers. Avoid writes while computing a derived value."
    "No useful value. Updates the signal." "(@ count 4)")
   (update! (("signal" "transform")) "Apply a function to the signal's current value and store its result." "No useful value. Updates the signal."
    "(@ count (fn [n] (+ n 1)))")
   (batch (("body ...")) "Group writes so watchers run after the outer batch completes." "The result of the body."
    "(@ (%set-value! x 10) (%set-value! y 20))")
   (watch! (("cell" "callback")) "Subscribe to changes. The callback receives the new value and then the old value. Call the returned function to unsubscribe."
    "A zero-argument cleanup function." "(def stop (@ count (fn [new old] (display new))))\n(stop)")
   (dependencies (("cell")) "Inspect distinct direct inputs in first-read order from the last successful computation."
    "A list of cells." "(@ twice)")
   (describe (("cell")) "Inspect the cell's identity, name, kind, version, run count, timing and input IDs."
    "An association list." "(@ twice)")))

(document! "model"
 '((define-model (("name" "[field default] ...")) "Declare an immutable model in a Scheme library. In a .moi file use `defstruct`."
    "A constructor with defaults, predicate, accessors and updater." "(@ Counter [count 0])")))
(document! "state"
 '((event-fn (("tag" "fixed ...")) "Capture a symbol and any fixed arguments. Pass the result to a control that supplies one value."
    "A unary procedure that builds a message without dispatching it." "((@ :field 2) \"Tea\")  ; (field 2 \"Tea\")")
   (event-case (("message" "[(tag arg ...) body ...] ..." "[else fallback]"))
    "Match an event list by tag and exact payload length. The final else clause handles unknown or malformed events."
    "The result of the matching clause." "(@ event [(add n) (+ count n)] [else count])")
   (effects (("model" "[guard effect] ...")) "Evaluate guards in order. Only construct effects whose guard succeeds."
    "Two values, the next model and the enabled effects." "(@ model [changed? (%after :save 0.3)])")
   (with-effects "Return an update result with commands for the runtime to perform after committing the model."
    "Two values, the next model and the list of effects." "(@ model (%after :hide 2))")
   (extend-effects (("[next update]" "body ...")) "Bind the model from an update, then run another update. Both can return a model alone or a model and effects."
    "The final model and both effect lists combined in order." "(@ [next (update model event)]\n  (%with-effects next (%dispatch '(saved))))")
   (dispatch "Queue a message for the update loop after the model changes. Return this as an effect."
    "An effect procedure." "(%with-effects model (@ '(refresh)))")))
(document! "private/timers"
 '((after "Schedule one `(timer key elapsed)` event. Use a symbol key and at least 0.001 seconds. Reusing the key replaces the previous timer."
    "A one-shot timer effect." "(%with-effects model (@ :hide 2))")
   (every "Send `(timer key elapsed)` repeatedly. Give a symbol key and interval of at least 0.001 seconds. Elapsed time is in seconds."
    "A repeating timer effect." "(%with-effects model (@ :tick 1))")
   (cancel "Stop a scheduled timer by its symbol key." "A cancellation effect." "(%with-effects model (@ :tick))")))

(document! "private/loop"
 '((run "Start the drawing loop. The update function takes the model and event. The view draws the model directly. An optional error handler receives a failure."
    "Registers the application entry point." "(@ initial update draw)")
   (run-app "Start the legacy loop. Draw receives a time and returns the delay until the next redraw. Tap receives x and y."
    "Registers the application entry point." "(@ draw (fn [x y] (display x)))")
   (failure? (("value")) "Test whether a value is a runtime failure." "A boolean." "(@ issue)")
   (failure-phase (("failure")) "Identify the phase that failed, such as `:update` or `:view`." "A symbol." "(@ issue)")
   (failure-event (("failure")) "Inspect the message associated with a failure." "The event or `#f`." "(@ issue)")
   (failure-condition (("failure")) "Inspect the underlying exception in an error handler." "The original raised condition." "(@ issue)")))
(document! "private/native"
 '((clear (("rgb")) "Fill the drawing area with a solid RGB color." "No useful value. Clears the frame." "(@ #x102030)")
   (rect (("left" "top" "width" "height" "rgb")) "Draw a filled rectangle with integer coordinates and an RGB color."
    "No useful value. Draws into the current frame." "(@ 16 24 80 40 #x65d4b0)")
   (text (("left" "top" "scale" "rgb" "string")) "Draw simple bitmap text at an integer scale. For styled text use a canvas label."
    "No useful value. Draws into the current frame." "(@ 12 16 2 #xffffff \"Ready\")")
   (seconds (()) "Read elapsed time from the SDL clock." "A floating-point number of seconds." "(def start (@))")
   (log-line (("string")) "Write a string to the platform log." "No useful value." "(@ \"Ready\")")
   (close-sensor (()) "Release open motion sensors when sampling is finished." "No useful value." "(@)")
   (haptic (()) "Request haptic feedback on a supported device." "No useful value." "(@)")))
(document! "draw"
 '((center "Center bitmap text in the legacy 360-unit canvas. Give a top coordinate, integer scale, RGB color and string."
    "No useful value. Draws into the current frame." "(@ 80 2 #xffffff \"Ready\")")))
(document! "device"
 '((battery "Check the current battery charge." "A percentage from 0 to 100 or `#f` if unknown." "(@)")
   (accelerometer "Read acceleration along the three sensor axes." "An x, y, z vector or `#f` if unavailable." "(@)")
   (gyroscope "Read angular velocity along the three sensor axes." "An x, y, z vector or `#f` if unavailable." "(@)")))
(document! #f
 '((request-quit! (()) "Request a normal application shutdown at the next poll. Finish saving first. The update loop receives one stop event."
    "#t if the host accepted the request, #f outside a running host." "(@)")
   (haptic-effect "Request tactile feedback after committing an update."
    "An effect procedure." "(%with-effects model (@))")))

(document! "navigation"
 '((screen "Describe a destination by a symbol, an optional argument and optional local state."
    "A screen ready to add to navigation." "(@ :detail 42)")
   (screen? (("value")) "Test whether a value is a screen." "A boolean." "(@ route)")
   (name (("screen")) "Read a screen's route name." "A symbol." "(@ (%current nav))")
   (argument (("screen")) "Read the argument supplied to the screen." "The argument or `#f` by default." "(@ route)")
   (state (("screen")) "Read the local state of this visit." "The saved value or `#f` by default." "(@ route)")
   (id (("screen")) "Read the identity of this particular visit." "An integer or `#f` before the screen is added." "(@ route)")
   (start "Start one tab per root screen. Each root needs a distinct name. The first tab is selected."
    "A navigation state." "(@ (%screen :home) (%screen :settings))")
   (navigation? (("value")) "Test whether a value is navigation state." "A boolean." "(@ nav)")
   (current "Read the top screen in the active tab." "A screen." "(@ nav)")
   (active-tab (("nav")) "Read the active tab's key." "A route symbol." "(@ nav)")
   (tab-names "List tab keys in their original order." "A list of symbols." "(@ nav)")
   (screens "Inspect the active tab's stack." "A list of screens, current first." "(@ nav)")
   (can-go-back? "Check whether Back can pop a screen or switch to the first tab." "A boolean." "(@ nav)")
   (push (("navigation" "screen")) "Open a new visit on the active tab, keeping the previous screen below it."
    "The next navigation state." "(@ nav (%screen :detail item.id))")
   (replace (("navigation" "screen")) "Swap the current screen for a fresh visit at the same stack depth."
    "The next navigation state." "(@ nav (%screen :home))")
   (back "Pop a screen or return to the first tab when already at a tab root."
    "The next navigation state, unchanged at the first root." "(@ nav)")
   (select-tab "Switch to an existing tab by symbol, preserving each stack." "The next navigation state." "(@ nav :settings)")
   (reset-tab "Return the active tab to its root screen." "The next navigation state." "(@ nav)")
   (set-state "Replace the current screen's local state, retaining its visit ID."
    "The next navigation state." "(@ nav draft)")
   (handle "Apply a navigation host event for Back, a tab change or a gesture. Events for a stale visit are ignored."
    "The next navigation state." "(@ nav event)")
   (gesture "Process a navigation drag, release or cancel event. Releasing at or beyond one third completes Back."
    "The next navigation state." "(@ nav event)")
   (progress (("nav")) "Read the current Back gesture distance." "A fraction from 0 to 1." "(@ nav)")
   (transition (("nav")) "Identify the latest navigation action, such as `:push`, `:back` or `:tab`." "A symbol." "(@ nav)")
   (departing (("nav")) "Read the screen leaving during the current transition." "A screen or `#f`." "(@ nav)")
   (snapshot "Save the active tab and screen stacks as data. Use serializable values for arguments and local state."
    "A versioned list without transient IDs or drag progress." "(@ nav)")
   (restore "Rebuild matching tabs from saved data. The predicate must accept each restored screen. New visits receive fresh IDs."
    "The restored navigation state or the supplied fallback." "(@ initial saved valid-screen?)")
   (link-parts "Split a deep link for a specified scheme into path components. Validate the route before opening it."
    "A list of strings or `#f` for an invalid link." "(@ \"notes\" \"notes://item/42\")")))
