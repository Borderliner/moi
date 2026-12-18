(document! "view/tree"
 '((native-view (("key" "provider" "settings")) "Mount a keyed Android child above its SDL rectangle. Supply a registered string name and public settings string. Size it with view/size or view/at."
    "An element. Events are (native-view key name data width height)." "(@ :preview \"tile\" \"day\")")
   (native-dock (("key" "provider" "settings")) "Request the single bottom slot from an Android provider. Place it in a stack. The host reserves space only when ready, visible and fitting."
    "A zero-size marker. Check view/native-views? for a desktop fallback." "(@ :footer \"tile\" \"night\")")
   (native-visible? (("tree" "node")) "Check whether a mounted native node is enabled and outside inert or retiring modal content."
    "A boolean before Android applies keyboard and fit checks." "(@ tree node)")
   (forget-components! "Invalidate a mounted tree's memoized components so they rebuild on reconciliation."
    "No useful value." "(@ tree)")
   (component-cells "Collect the reactive cells for mounted component branches."
    "A list of cells for inspection." "(map reactive/describe (@ tree))")
   (field-hit (() ("handler")) "Read or install the text hit tester. Its arguments are tree, field node, x, y and a drag flag."
    "The handler or `#f` when read." "(parameterize ((@ hit-test)) (dispatch-input))")
   (field-move (() ("handler")) "Read or install the text movement callback that accepts a tree, field node and key."
    "The handler when read." "(parameterize ((@ move-cursor)) (dispatch-input))")
   (tree-editor (("tree")) "Access the tree's internal text editing state. Prefer `selected-text` for normal reads."
    "The editor instance." "(@ tree)")
   (hidden-source? (("tree" "node")) "Check whether a shared transition hides an inert source behind an active counterpart."
    "A truthy result when hidden, otherwise `#f`." "(@ tree node)")
   (modal-layer "Wrap a page in a controlled :dialog, :sheet, :left or :right overlay. Pass #f for closed content and a boolean outside dismissal policy."
    "A clipped modal root." "(@ :review page panel '(close) :sheet #t)")
   (modal-closing? "Check whether a mounted overlay is retiring and still owns Back."
    "A boolean." "(@ tree)")
   (backdrop-level "Read the mounted backdrop’s dimming multiplier for custom painting."
    "A number between zero and one." "(@ scrim-node)")
   (backdrop "Create a background element for a modal layer. The flag controls dimming."
    "A backdrop element." "(@ :scrim #t)")
   (inherit-actions "Copy the back and wheel handlers supplied by the base element."
    "An element with inherited handlers." "(@ page wrapper)")
   (constrain-like "Apply the child's width and height constraints to another element."
    "The constrained element." "(@ content wrapper)")
   (matrix "Arrange a list of children in a keyed grid with the specified columns and gap."
    "A grid element." "(@ :tiles 3 8 cards)")
   (active-tooltip "Look for a tooltip on a pressed, keyboard-focused or hovered node."
    "A pair of node and hint, or `#f`." "(@ tree)")
   (placeholder "Create a keyed loading skeleton for the default painter."
    "A skeleton element." "(@ :loading)")
   (tree-revision (("tree")) "Read the revision of the mounted tree."
    "A revision number." "(@ tree)")
   (tree-dragging (("tree")) "Identify the scroll viewport currently being dragged."
    "A node ID or `#f` when idle." "(@ tree)")
   (tracking-position? "Check whether dragging or pointer capture needs continued position updates."
    "A truthy result while tracking, otherwise `#f`." "(@ tree)")
   (node-children (("node")) "Read the immediate children of a mounted node."
    "A list of nodes." "(map %node-key (@ node))")
   (make-frame-painter "Create a painter that retains animation origins across frames. Pass time, a reduced-motion flag and a paint thunk on each call."
    "A procedure reporting whether any animations remain active." "(def paint-frame (@))\n(paint-frame now #f draw)")
   (back-message "Read the back action from the root element of a mounted tree."
    "The configured message or `#f`." "(@ tree)")))

;; Public UI constructors, modifiers and mounted state. Keep examples in
;; application syntax, even for procedures implemented in Scheme.
(document! "view"
 '((native-views? (()) "Check whether this build has a native view host. Android enables it when a selected plugin registers views."
    "A boolean. Use a Scheme fallback when false." "(@)")
   (run "Start the UI with an initial model, an update function taking model and event, and a view taking the model. The optional error handler receives a failure."
    "Registers the application entry point. The host owns the event loop." "(@ initial update view)")
   (run-sized "Like `run`, but the view takes the model and the safe layout rectangle. Rebuilds when the available area changes."
    "Registers a size-aware UI application." "(@ initial update (fn [model safe] (page model safe)))")
   (run-viewport "Start an edge-to-edge app. The view receives [model screen safe] in logical coordinates. Draw across screen and keep controls inside safe. Use run-sized when the whole layout should stay inside safe."
    "Registers the root view and event handler. The host owns the event loop." "(@ initial update (fn [model screen safe] (page model screen safe)))")
   (system-bars! "Set status and navigation icon contrast independently. Use `#t` for dark icons on a light background."
    "No useful value. Updates platform UI." "(@ #t #t)")
   (paint-local (("[tree node width height]" "element" "body ..."))
    "Paint from the top left of a mounted element. The body runs at draw time and the underlying control handles input."
    "The element with a local painter." "(@ [tree node w h] control (draw tree node w h))")
   (default-paint (("tree" "node")) "Call the standard renderer from a custom painter with the current tree and node. Draw your overlay afterward."
    "No useful value. Draws the control." "(@ tree node)")
   (reduce-motion? (() ("flag")) "Read or override the application's preference. System reduced motion also takes precedence."
    "A boolean when read. Setting the parameter changes subsequent rendering." "(parameterize ((@ #t)) (start-app))")
   (transparency? (() ("flag")) "Read or set permission to use translucent surfaces. Use `#f` to request solid backgrounds."
    "A boolean when read." "(@ #f)")))

(document! "view/tree"
 '((button "Create a keyed button. Use a unique sibling key, a visible string and an event message to send on activation."
    "A button element." "(@ :save \"Save\" '(save))")
   (text-button "Use a text-only button for secondary actions. Supply a stable key, label and activation message."
    "A button element with text styling." "(@ :cancel \"Cancel\" '(dismiss))")
   (icon-button "Use `:star`, `:plus`, `:close` or an SVG path. Give an asset an accessible name. Built-in icons allow `#f` for the default name."
    "A button element that sends the given message." "(@ :add :plus \"Add task\" '(add))")
   (label "Display a string using the current type style. The key must be unique among siblings."
    "A label element." "(@ :heading \"Today\")")
   (checkbox "Show a label and a boolean check state. Send the given event on activation and change the value in your update handler."
    "A checkbox element." "(@ :done \"Done\" task.done? '(toggle))")
   (checkmark "Show just the checkbox mark. Supply an accessible name, a boolean and an event message."
    "A compact checkbox element." "(@ :done \"Mark done\" task.done? '(toggle))")
   (switch "Show a named on/off control. Supply the current boolean and the message to send when activated."
    "An animated switch element." "(@ :alerts \"Alerts\" enabled? '(toggle-alerts))")
   (radio "Supply the current boolean and a selection message. Use the same optional group key for related radio buttons."
    "A radio button element." "(@ :day \"Day\" day? '(select day) :theme)")
   (slider "Set a value within the inclusive range `low` to `high`. Use a positive step. The change procedure builds an event from the new number."
    "A slider element." "(@ :level \"Volume\" 65 0 100 1\n   (fn [n] (list 'volume n)))")
   (slider-preview "Send preview events while the thumb moves and a single change event on release."
    "A slider with a separate preview callback." "(@ (fn [x] (list 'preview x)) volume-slider)")
   (progress-bar "Show a named fraction from 0 to 1. Use `0.5` for halfway."
    "A read-only progress indicator." "(@ :sync \"Syncing\" 0.5)")
   (choice "Show the selected text and a boolean open state. Activation sends the supplied toggle message."
    "A choice element for a selector." "(@ :language \"Language\" \"English\" open? '(toggle))")
   (field-content "Place leading and trailing elements inside a field. Supply #f for either side. Use explicit widths or the theme control width. The slots follow layout direction."
    "A field with accessories." "(@ #f clear-button query)")
   (field-text-bounds "Get the editor rectangle inside a mounted field, excluding actions, padding and error text."
    "Logical bounds used by the text and keyboard." "(@ field-node)")
   (focus-within? "Check whether a mounted node or one of its descendants owns focus."
    "A boolean." "(@ tree search-field)")
   (field "Edit a single line. Pass an accessible name, the current string and a procedure that builds an event from the proposed text. Return the unchanged model to reject the edit and restore selection and undo history."
    "A text field element." "(@ :title \"Title\" task.title\n   (fn [s] (list 'rename s)))")
   (text-area "Edit multiple lines. Pass a label and the current string. The change function receives the proposed text and returns a message. Return the unchanged model to reject the edit."
    "A multiline text field element." "(@ :notes \"Notes\" notes (fn [s] (list 'edit s)))")
   (spacer "Fill unused space in a layout. Give each spacer its own sibling key."
    "A flexible empty element." "(@ :gap)")
   (row "Arrange children horizontally. Supply a unique key, a gap in logical units or a spacing token, and vertical alignment such as `:center`."
    "A row element." "(@ :actions :md :center\n  (%label :name \"Tasks\") (%spacer :gap)\n  (%button :add \"Add\" '(add)))")
   (column "Arrange children vertically. Supply a unique key, a gap in logical units or a spacing token, and horizontal alignment such as `:start`."
    "A column element." "(@ :body 12 :start\n  (%label :title \"Today\")\n  (%button :add \"Add\" '(add)))")
   (stack "Layer children from back to front. Set horizontal and vertical alignment with `:start`, `:center` or `:end`."
    "A stack element." "(@ :layers :center :end background controls)")
   (inset "Wrap one child with padding on all sides. Use a spacing token or a nonnegative amount in logical units."
    "A padded element." "(@ :page :lg (%label :title \"Tasks\"))")
   (size (("width" "height" "el")) "Set width and height constraints on an element. Use a fixed length, a flex constraint or `#f` for a flexible dimension."
    "An element with the requested constraints." "(@ #f 52 (%button :save \"Save\" '(save)))")
   (surface "Wrap a child in a themed surface. Choose `:solid` or `:glass` and a padding amount or token. Glass can fall back to solid."
    "A surface element." "(@ :panel :glass :md content)")
   (canvas "Give a custom drawing area a key. The painter receives the mounted tree and node. Use the node bounds to position the artwork."
    "A canvas element." "(@ :art (fn [tree node]\n  (draw-art (%node-bounds node))))")
   (with-modifiers (("([modifier args ...] ...)" "element"))
    "Wrap the element in modifiers. The first modifier is outermost. Each receives the nested element as its last argument."
    "The modified element." "(@ ([%size 160 52] [%corner-radius :pill])\n  (%button :save \"Save\" '(save)))")
   (for (("(parent args ...)" "([item items] ...)" "body ..."))
    "Map the body over one or more lists and pass the resulting children to the parent constructor. Give each child a unique key."
    "The parent element." "(@ (%column :tasks 8 :start) ([task tasks])\n  (%label task.id task.title))")
   (define-component (("(name args ...)" "body ..."))
    "Define a Scheme component with optional trailing `[name default]` arguments. In a .moi file use `defview`."
    "A procedure that returns one element." "(@ (title value) (%label 'heading value))")
   (memo "Give a subtree its own reactive dependencies. Read signals inside the builder. Pass changing non-signal values in inputs, or '() for none. The mounted subtree is reused until its inputs or tracked values change."
    "A deferred UI element with the supplied key. Use reactive/computed for a derived value." "(@ :counter '()\n  (fn [] (%label :value (number->string (reactive/get clicks)))))")
   (keyed "Set a stable sibling identity. Use a string, symbol or exact integer. Preserve it when reordering a list."
    "The element with a new key." "(@ task.id (task-card task))")
   (themed "Apply a theme to an element and its descendants. Nested theme overrides remain local to their subtrees."
    "A themed element." "(@ theme/day page)")
   (type-style "Select a typography token such as `:title`, `:body` or `:caption` from the current theme."
    "The styled element." "(@ :title (%label :name \"Today\"))")
   (typography "Set size, weight and text color. Use `#f` to leave a setting unchanged. A size or color may also be a theme token."
    "The styled element." "(@ 18 :medium :primary (%label :price \"$42\"))")
   (corner-radius "Set a nonnegative radius in logical units or use a theme token such as `:panel` or `:pill`."
    "The element with rounded corners." "(@ :pill (%button :go \"Go\" '(go)))")
   (disabled "Pass `#t` to dim an element and block interaction."
    "The element with its disabled state set." "(@ saving? save-button)")
   (clip-children "Restrict descendant painting and pointer hits to this element's current bounds, including during transitions. This adds no scrolling or layout constraints."
    "An element with clipped children." "(@ (%stack :pages :start :start page))")
   (inert "Pass `#t` to exclude a subtree from input, focus and accessibility while keeping it mounted."
    "The element with interaction suspended or restored." "(@ dialog-open? page)")
   (selected "Show a selected appearance according to a boolean in your model."
    "The element with selection styling." "(@ active? tab)")
   (at "Size an element and offset it relative to its layout position. Use a start-aligned stack for absolute coordinates."
    "A positioned element." "(@ 16 24 96 44 control)")
   (interaction (("tree" "node")) "Read the dominant interaction state for a mounted node. Keyboard focus takes precedence over hover."
    "One of disabled, pressed, focus, hover or idle." "(@ tree node)")
   (root-animation "Read the current value of a named animation channel attached to the root element."
    "A number." "(@ tree 'night)")
   (paint "Replace a control's drawing with a procedure taking the mounted tree and node. Call `view/default-paint` from `moi/view` to include the built-in appearance."
    "The element with its painter installed." "(@ (fn [tree node]\n     (canvas/rectangle (%node-bounds node) #x92f4cd)) control)")
   (gestures "Receive a gesture list for drag, drag-end, long press, tap or cancellation. The handler returns an application event or `#f`."
    "An element with gesture handling." "(@ (fn [e] (and (eq? (car e) :tap) '(open))) art)")
   (autofocus "Request focus when a new enabled control mounts. Surviving keyed controls keep their existing focus."
    "The element with a focus request." "(@ name-field)")
   (on-submit "Send the given event when a field is submitted. A validation error prevents submission."
    "A field with a submit action." "(@ '(save) title-field)")
   (on-back "Handle Escape or Android Back by sending a message. Apply this modifier to the UI root."
    "The root element with a back action." "(@ '(close) page)")
   (on-wheel "Handle vertical scrolling at the root. The procedure takes a delta or a delta and pointer coordinates, and returns a message or `#f`."
    "The root element with wheel handling." "(@ (fn [dy] (list 'scroll dy)) page)")
   (input-mode "Choose `:text`, `:password`, `:number` or `:email` for a field. Multiline fields accept only `:text`."
    "A field with a keyboard mode." "(@ :email email-field)")
   (validation-error "Show a nonempty error string on a field. Use `#f` to clear it."
    "The field with its validation state." "(@ (and empty? \"Required\") name-field)")
   (direction "Set the subtree's writing direction to `:ltr`, `:rtl` or `:auto`."
    "An element with a direction override." "(@ :rtl page)")
   (accessible-name "Override the spoken label with a nonempty string, for example to distinguish repeated actions."
    "The element with an accessible name." "(@ \"Delete draft\" remove-button)")
   (tooltip "Supply a nonempty hint for hover, keyboard focus and press. It also contributes to the accessible label."
    "The element with a tooltip." "(@ \"Save this draft\" save-button)")))

(document! "view/tree"
 '((scroll-view "Place one child in a scrollable viewport. The default axis is `:vertical`. Supply `:horizontal` for a sideways list."
    "A scrollable element." "(@ :feed (%column :items 8 :start first second))")
   (estimated-height (("height") ("height" "revision"))
    "Estimate unmounted lazy rows in logical units (at least 1). Change revision when language or typography changes. Width changes invalidate measurements automatically."
    "A measured height policy for lazy-column." "(@ 80 locale)")
   (lazy-column "Render visible items with stable keys. Use a fixed height (default 56) or estimated-height to measure each mounted row. Measured renderers can take item and available width."
    "A virtualized vertical list element." "(@ :tasks tasks (fn [t] t.id) task-card 72)")
   (make-indicator-painter "Return a traversal callback. Before each node and once with #f at the end, flush completed viewport overlays through draw(node, bounds, opacity)."
    "A procedure accepting a node or #f." "(define overlays (@ tree draw-thumb))")
   (scroll-indicators "Add overlay thumbs to a viewport. Use :auto (default) for edge hover and scroll feedback, :always for persistent indicators or :never to hide them. No space is reserved."
    "A viewport with an indicator policy." "(@ :auto (%scroll-view :settings content))")
   (content-padding (("pad" "viewport") ("start" "top" "end" "bottom" "viewport"))
    "Add nonnegative logical padding inside a scroll view or lazy column. Start and end follow layout direction. No spacer items are mounted."
    "A padded viewport element." "(@ 8 0 8 24 (%scroll-view :settings content))")
   (scroll-to "Request an absolute offset in logical units. Change the token for a new request."
    "The scroll element with a pending jump." "(@ 0 revision feed)")
   (scroll-by "Request a relative offset in logical units. Change the token to repeat the request."
    "The scroll element with a pending move." "(@ 120 revision feed)")
   (scroll-to! (("tree" "node" "position")) "Move a mounted viewport immediately. Read its nodes again if visible rows changed."
    "Updates the tree in place." "(@ tree viewport 0)")
   (scroll-by! (("tree" "node" "distance")) "Move a mounted viewport by a signed distance in logical units."
    "Updates the tree in place." "(@ tree viewport 56)")
   (transition "Animate geometry changes for a keyed element. Pass a motion token, curve or `#f` to disable the transition."
    "An element with a layout transition." "(@ :move panel)")
   (enter-from "Animate from an initial horizontal and vertical displacement to the element's layout position."
    "An element with an entry transition." "(@ 0 48 :move panel)")
   (presence (("key" "visible?" "enter" "exit" "element"))
    "Keep this slot mounted. It builds the child only while visible, releases input on close and removes the child when its exit completes."
    "A keyed overlay slot." "(@ :dialog visible? (%slide-in 'bottom 'move) (%slide-out 'bottom 'move) panel)")
   (slide-in "Choose the starting edge of a presence slot and the arrival curve."
    "An entry transition." "(@ 'bottom 'move)")
   (slide-out "Choose the destination edge of a presence slot and the departure curve."
    "An exit transition." "(@ 'right 'move)")
   (slide (("visible?" "[x y enter-curve]" "[off-x off-y exit-curve]" "element"))
    "Move one keyed element between visible and hidden offsets. Keep it mounted during exit. Hiding stops input immediately."
    "An interruptible sliding element." "(@ open? [0 0 :move] [0 420 :quick] sheet)")
   (shared "Associate matching elements across different screens by a stable key. The new element can animate from the previous geometry."
    "A shared transition element." "(@ photo.id thumbnail)")
   (offset "Translate an element by horizontal and vertical distances in logical units."
    "The positioned element." "(@ 12 -4 badge)")
   (animate "Give a numeric animation channel a symbol, target value and curve. Read the current value in a painter with `animated`."
    "The element with a named animation channel." "(@ :progress fraction :quick bar)")
   (animated (("node" "name")) "Read an existing animation channel by symbol on the mounted node."
    "The current numeric value." "(@ node :progress)")
   (animation-time "Request animation frames from a UI paint callback. Keep the key stable to measure elapsed time."
    "Seconds since the first consecutive request for this key, or `#f` with reduced motion." "(@ :spinner)")
   (marquee "Scroll overflowing content back and forth during painting. Supply the excess width, optionally speed in units per second and hold time in seconds."
    "The current offset, or `#f` if the content fits or motion is reduced." "(@ :title (- text-width available) 43 1.45)")
   (advance! "Advance a mounted tree by a nonnegative number of seconds. Useful for testing motion without a display."
    "Whether animations or scrolling remain in progress." "(@ tree 0.016)")
   (animating? "Check whether the tree has moving nodes or scroll animations." "A boolean." "(@ tree)")
   (reduced-motion? (("tree")) "Check the mounted tree's motion policy." "A boolean." "(@ tree)")
   (set-reduced-motion! "Set the tree's motion policy. Enabling reduced motion settles active transitions."
    "Updates the tree in place." "(@ tree #t)")
   (make-tree "Create a separate tree to test a view without a running app. Use `reconcile!` to mount elements."
    "An empty UI tree." "(def tree (@))")
   (reconcile! "Mount or update an element tree within a layout rectangle. Reuse the same tree to preserve keyed identity."
    "The updated tree." "(@ tree (view model) (layout/bounds 0 0 360 640))")
   (nodes (("tree")) "Read mounted nodes in layout order, including containers." "A list of nodes." "(@ tree)")
   (semantics "Select visible, non-inert labels, controls, scrollable views and progress indicators."
    "A list of nodes exposed to accessibility services." "(@ tree)")
   (input! "Route a UI event through a mounted tree. For a pointer gesture send down and up events with coordinates and timestamps in seconds."
    "An application message or `#f`." "(@ tree '(down 24 32 0.0))\n(@ tree '(up 24 32 0.1))")
   (focused "Find the node with keyboard focus." "A node or `#f`." "(@ tree)")
   (hovered "Find the current pointer hover target." "A node or `#f`." "(@ tree)")
   (pressed "Find the captured control while a press remains active." "A node or `#f`." "(@ tree)")
   (focus-visible? "Check whether keyboard focus should be drawn." "A truthy value for visible keyboard focus, otherwise `#f`." "(@ tree)")
   (cursor "Read the editing caret position." "A text offset." "(@ tree)")
   (selection "Read the editing selection in increasing order." "A pair of start and end offsets." "(@ tree)")
   (selected-text "Read the selected text in the active field." "A string or `#f` for an empty selection or password field." "(@ tree)")
   (composition "Read the current IME composition. Password text is masked." "A string." "(@ tree)")))

;; Node queries share the same single-argument call shape.
(document! "view/tree"
  (map (lambda (item) (list (car item) '(("node")) (cadr item) (caddr item) "(@ node)"))
    '((node-id "Read the runtime identity assigned on mount." "An integer ID.")
      (node-key "Read the key used for reconciliation among siblings. Automatic keys are opaque. Supply an explicit key for a stable test selector." "A symbol, string or exact integer.")
      (node-role "Identify the node's kind, such as `:button` or `:field`." "A role symbol.")
      (node-name "Read the display name supplied to the constructor." "A string, empty for an unnamed node.")
      (node-value "Read the control's current model value. Passwords are masked." "The value for this role, or `#f`.")
      (node-bounds "Read layout geometry including current animation and scrolling." "A rectangle in logical units.")
      (node-visible-bounds "Intersect the node's rectangle with its clipping ancestors and scroll viewports." "The clipped rectangle in logical units.")
      (node-enabled? "Check the node's effective enabled state." "A boolean.")
      (node-selected? "Check whether selection styling is enabled." "The selection flag.")
      (node-painter "Read the custom painter, if installed." "A procedure accepting a tree and node, or `#f`.")
      (node-accessible-name "Read the spoken label including any tooltip." "A string.")
      (node-text-button? "Check for the text-only button style." "A boolean.")
      (node-range "Read a slider or progress indicator's numeric constraints." "A list of minimum, maximum and step, or `#f`.")
      (slider-track "Get the drawable track of a mounted slider." "A layout rectangle.")
      (node-input-mode "Read the text input mode." "One of `:text`, `:password`, `:number` or `:email`.")
      (node-error "Read a field's validation error." "A message string or `#f`.")
      (node-multiline? "Check whether the field accepts multiple lines." "A boolean.")
      (node-direction "Read the writing direction inherited by the node." "A direction symbol.")
      (node-theme "Get the theme in effect at this point in the tree." "A theme.")
      (node-type "Read the typography token for this node." "A type style symbol.")
      (node-finish "Read the configured surface finish." "`:glass`, `:solid` or `#f`.")
      (node-font-size "Resolve the node's font size against its theme." "A numeric size.")
      (node-font-weight "Read the effective text weight." "A font weight symbol.")
      (node-text-color "Resolve the node's foreground color against its theme." "An RGB integer.")
      (node-radius "Resolve the node's corner radius." "A nonnegative length.")
      (node-icon "Read the configured icon." "A built-in icon symbol, SVG path or `#f`.")
      (scroll-position "Read a mounted viewport's offset." "A distance in logical units.")
      (scroll-limit "Read the maximum scroll offset of a mounted viewport." "A distance in logical units."))))

(document! "controls"
 '((card "Put one child in a solid surface with optional padding. Defaults to `:md`."
    "A card element." "(@ :summary 16 content)")
   (search-field "Pass a label, the current query string and a procedure that builds an event from the next query. Clearing sends the empty string."
    "A text field with a conditional clear button." "(@ :find \"Search\" query (fn [s] (list 'search s)))")
   (dropdown "Pass a list of key and label pairs, selected key, open flag, toggle event and a procedure mapping a chosen key to an event."
    "A selector element with the current options." "(@ :sort \"Sort\" '((date . \"Date\") (name . \"Name\"))\n  :date open? '(toggle) (fn [k] (list 'sort k)))")
   (date-picker "Give the current date as a list of year, month and day. The change procedure receives a new date list. Week start is 0 for Sunday through 6 for Saturday."
    "A calendar element." "(@ :due \"Due\" '(2026 12 14) (fn [d] (list 'due d)) 1)")
   (time-picker "Use minutes since midnight from 0 to 1439. The change procedure builds a message from the new total."
    "A time selector with hour and minute sliders." "(@ :alarm \"Alarm\" 510 (fn [t] (list 'alarm t)))")
   (grid "Fit as many columns as possible in the available width. Give a minimum cell width, fixed height, gap and list of keyed children."
    "A responsive grid element." "(@ :grid width 140 96 12 cards)")
   (split-view "Place two children side by side when width reaches the breakpoint. Below it, stack them vertically."
    "A responsive two-pane element." "(@ :panes width 720 16 sidebar content)")
   (tabs "Use a list of unique key and label pairs. Supply the selected key and a procedure mapping a tab key to a message."
    "A row of selectable tabs." "(@ :tabs '((all . \"All\") (done . \"Done\")) :all\n  (fn [k] (list 'filter k)))")
   (navigation-bar "Show labeled destinations in a bar. Supply key and label pairs, the selected key and a message constructor."
    "A navigation bar element." "(@ :nav destinations current (fn [k] (list 'go k)))")
   (safe-content "Position one child inside the safe rectangle from `run-viewport`. The outer layer still fills the screen."
    "A full-screen root with inset content." "(@ :page safe body)")
   (sheet-panel "Supply screen and safe rectangles, a desired content height and one child. Reserve room for system insets and rounded edges."
    "A panel for a bottom sheet." "(@ :panel screen safe 320 editor)")
   (toast "Show a short message. Let the model and a timer control when it disappears."
    "A notification element." "(@ :saved \"Draft saved\")")
   (snackbar "Show a short message with an action label and event to send if the user activates it."
    "A notification element with a button." "(@ :removed \"Task removed\" \"Undo\" '(undo))")
   (skeleton "Reserve a positive height for content that is still loading."
    "A placeholder element." "(@ :cover 160)")
   (loading "Show status text and placeholders while status is truthy. Pass `#f` to call the zero-argument content builder."
    "A loading or content element." "(@ :results (and busy? \"Loading\") (fn [] (results items)))")))

(document! "navigation/ui"
 '((dialog "Overlay a centered panel on a mounted page. Pass `#f` for content when closed. Tapping outside sends the dismissal message by default. Pass `#f` as the fifth argument to disable outside dismissal while keeping Back and Escape."
    "A modal root element." "(@ :confirm page (and open? prompt) '(dismiss))")
   (bottom-sheet "Anchor content to the bottom above a dimmed page. Pass `#f` to close. Back or a tap outside sends the dismissal message. A final #f disables outside dismissal."
    "A modal root element that keeps the page mounted." "(@ :editor page (and editing? form) '(close))")
   (drawer "Slide content from the physical `:left` or `:right` edge. Pass `#f` for closed content and an event for dismissal. A final #f disables outside dismissal."
    "A modal drawer element." "(@ :menu page (and open? links) '(close) :left)")
   (tabs "Render the navigation state's tabs. The label procedure maps each tab name to a string."
    "A row of buttons that send navigation events." "(@ :tabs nav symbol->string)")
   (host "Render each active visit using a procedure that returns an element. Supply the viewport width and optional `:auto`, `:ltr` or `:rtl` direction."
    "A navigation root with transitions and back handling." "(@ :pages nav width render-page)")))
