(document! "test"
 '((test (("name" "body ..."))
    "Run a named test. Use a nonempty string and create fresh state inside the body. Project tests can select names with --filter."
    "Reports a pass or failure. No useful value." "(@ \"initial count\" (expect initial => 0))")
   (test-each (("name" "[arguments ...]" "[[values ...] ...]" "body ..."))
    "Run the body independently for each row, numbered from one. Rows must match the parameter count. Filtered rows do not evaluate inputs."
    "Reports one result per selected row." "(@ \"sum\" [a b n] [[1 2 3] [2 2 4]] (expect (+ a b) => n))")
   (expect (("predicate") ("actual" "=>" "expected"))
    "Require a truthy value or compare two values using equal?. Evaluates each operand once, actual first. Use (= x y) for numeric equality or (eq? x y) for identity."
    "Raises on failure with source context. No useful value on success." "(@ (reverse '(1 2)) => '(2 1))")
   (expect-near (("actual" "=>" "expected" "tolerance"))
    "Check that the absolute difference is at most the finite nonnegative tolerance."
    "Raises on mismatch. No useful value on success." "(@ (+ .1 .2) => .3 1e-8)")
   (expect-raises (("predicate" "expression"))
    "Evaluate the expression once and require an exception accepted by the predicate. Unexpected exceptions propagate."
    "Raises if the expression succeeds. No useful value on success." "(@ error? (error 'input \"invalid\"))")
   (with-fixture (("[name acquire release]" "body ..."))
    "Bind the acquired resource for the body and cleanup expression. Cleanup runs on exit even after an exception."
    "The body’s values on normal exit." "(@ [p (open-input-string \"ok\") (close-port p)] (expect (read p) => 'ok))")))

(document! "test/screen"
 '((mount "Lay out a component in a fresh headless tree at a logical width and height."
    "The mounted tree. No native window is created." "(@ page 400 800)")
   (render! "Reconcile a component into the existing tree with new dimensions. Pass the updated view explicitly."
    "The same tree after layout." "(@ tree page 400 800)")
   (node "Look up a mounted node by key. Missing or duplicate keys raise an error."
    "The matching node." "(@ tree :save)")
   (text "Read the name of the unique node with this key. This does not inspect rendered pixels."
    "The node’s name string." "(@ tree :save)")
   (send! (("tree" "event")) "Route an input event through a headless tree. The test drives the model update."
    "The resulting message or #f." "(@ tree '(down 20 20 0))")
   (tap! "Send a press and release at the center of the keyed node. Optional start time in seconds defaults to zero."
    "The release event's result." "(@ tree :save)")
   (advance! (("tree" "seconds")) "Advance mounted animations by a finite nonnegative interval. Does not wait for wall time."
    "The result of the tree animation step." "(@ tree .016)")
   (mount-at "Mount a fresh headless screen inside a layout/bounds rectangle, including its nonzero origin."
    "The mounted tree." "(@ page (layout/bounds 32 8 360 640))")
   (render-at! "Reconcile a mounted tree at the supplied logical bounds. Preserves keyed state."
    "The same tree after layout." "(@ tree page (layout/bounds 32 8 360 640))")
   (focused? "Check whether the unique keyed node owns input focus. Missing or duplicate keys raise."
    "A boolean, independent of the focus ring." "(@ tree :search)")
   (accessible-name "Read the accessibility label for a unique key, including explicit overrides."
    "The node's accessible name." "(@ tree :save)")
   (role "Inspect the semantic role of the unique keyed node. This does not query a native screen reader."
    "The role symbol." "(@ tree :save)")
   (pixel-differences "Count different pixels in packed RGBA8 frames. Each channel has an inclusive tolerance of 0–255. Supply decoded pixels."
    "The number of pixels with at least one channel outside tolerance." "(@ expected actual 400 800 2)")))

;; Entries are (name [call shapes] description result example). Procedures
;; use their declared parameters. Macros supply their public call syntax.
(document! "ui"
 '((text (("string" "properties ..."))
    "Display a string as a label. Use a numeric font size or a theme token and a weight such as `:medium` or `:bold`."
    "A text element." "(@ \"Today\" (font-size :title) (font-weight :bold))")
   (button (("label" "(on-click message)" "properties ..."))
    "Show a button with a string label. Activation sends `message` to the update function. Use a quoted event list or construct one with `list`."
    "A button element." "(@ \"Save\" (on-click '(save)))")
   (icon-button (("icon" "(on-click message)" "properties ..."))
    "Use `:star`, `:plus`, `:close` or an SVG asset path. Supply `(name label)` for an asset. Activation sends the given event."
    "An icon button element." "(@ :star (name \"Favorite\") (on-click '(favorite)))")
   (checkbox (("(checked flag)" "(on-change message)" "properties ..."))
    "Show the model's boolean value. Toggling sends a message to update the model. Use `name` for the accessible label."
    "A checkmark element." "(@ (name \"Done\") (checked task.done?)\n   (on-change (list 'toggle task.id)))")
   (field (("label" "(value text)" "(on-change make-message)" "properties ..."))
    "Edit a single line of text. Supply the current string and a procedure that takes the proposed string and returns an event. Store the new value in your update function or return the unchanged model to reject the edit. Add (leading element) or (trailing element) for in-field actions."
    "A text field element." "(@ \"Name\" (value user.name)\n   (on-change (fn [s] (list 'rename s))))")
   (row (("[(options ...)]" "children ..."))
    "Arrange elements horizontally. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Static children get automatic keys by kind and occurrence. Give moving items stable IDs with `(key id)`."
    "A row element." "(@ (options (gap :md))\n  (%text \"Draft\") (%spacer)\n  (%button \"Save\" (on-click '(save))))")
   (column (("[(options ...)]" "children ..."))
    "Arrange elements vertically. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Static children get automatic keys by kind and occurrence. Give moving items stable IDs with `(key id)`."
    "A column element." "(@ (options (gap 12) (align :start))\n  (%spacer)\n  (%text \"Today\")\n  (%button \"Add\" (on-click '(add)))\n  (%spacer))")
   (spacer (("properties ..."))
    "Share unused space in a row or column. Repeated spacers get automatic keys. Place one on either side of a control to center it."
    "A flexible spacer element." "(%row (@) (%text \"Centered\") (@))")
   (card (("child" "properties ..."))
    "Wrap one child in a themed surface. Padding defaults to `:lg`. The finish can be `:solid` or `:glass`."
    "A surface element." "(@ (%text \"Summary\") (padding 16) (corner-radius 20))")
   (component (("element" "properties ..."))
    "Apply properties to the root of an existing element, keeping its children and avoiding an extra layout node."
    "The modified element." "(@ (task-card task) (key task.id) (animate :spring))")
   (each (("[item items]" "(key id)" "child"))
    "Build one child per list item inside a row or column. A key is required. Use a stable, unique item ID so focus and animations follow items when reordered."
    "A list of keyed children, spliced into the parent." "(@ [task tasks] (key task.id)\n  (%text task.title))")))

(document! "syntax"
 '((def (("name" "value") ("name" "docstring" "value"))
    "Bind the result of an expression. An optional documentation string is available to `doc` and editor hover."
    "The named value." "(@ limit \"Page size.\" 20)")
   (defn (("name" "[args ...]" "body ...") ("name" "docstring" "[args ...]" "body ...") ("name" "case" "[[args ...] body ...]" "...")
          ("name" "docstring" "case" "[[args ...] body ...]" "..."))
    "Define a function. Parameters support patterns and a final `& rest`. Put an optional docstring after the name. Use `case` for multiple arities."
    "A procedure whose result is its last expression." "(@ double \"Double a number.\" [n] (* 2 n))")
   (fn (("[args ...]" "body ...") ("docstring" "[args ...]" "body ...")
        ("case" "[[args ...] body ...]" "...") ("docstring" "case" "[[args ...] body ...]" "..."))
    "Create an anonymous function. Parameters can destructure values. Use `case` for several arities. Binding it with `def` preserves its optional docstring."
    "A procedure that evaluates the body when called." "(map (@ [n] (* n n)) '(1 2 3))")
   (doc (("name"))
    "Read the documentation attached to a binding, including through an import or rename."
    "The docstring, or `#f` if absent." "(def answer \"The result.\" 42)\n(@ answer)")
   (defstruct (("Name" "field or [field default] ..."))
    "Define an immutable record. Bare fields are required for Name-new. A pair supplies a default. Use {Name field} in a pattern."
    "A positional constructor, Name-new, Name-update, a predicate and immutable accessors."
    "(@ Task id title [done? #f])\n(def task (Task-new [title \"Read\"] [id 1]))\n(Task-update task [done? #t])")
   (match (("value" "[pattern => result] ..." "[else => fallback]"))
    "Test one value against ordered patterns. Write `pattern when test => result` for a guard. Use _ to discard and {Type field} to extract a field. (:ok value) matches a tagged list."
    "The last expression of the first matching clause with a true guard, or the final else."
    "(@ reply\n  [(:ok n) when (positive? n) => n]\n  [else => 0])")
   (defview (("name" "[parameters ...]" "body ..."))
    "Define a component. Put required arguments before optional `[name default]` arguments. Return one element. A single unkeyed UI constructor as the body lets repeated calls in a row or column receive automatic keys. Forwarded elements retain their own keys."
    "A procedure that produces a UI element." "(@ title [task]\n  (ui/text task.title))")
   (defsignal (("name" "initial") ("name" "docstring" "initial"))
    "Create a writable signal once. Read its value with `@clicks` in .moi. Pass the cell itself to reactive/update! or reactive/set-value! in event handlers."
    "A named signal cell." "(@ clicks 0)\n(reactive/update! clicks add1)")
   (defcomputed (("name" "expression") ("name" "docstring" "expression"))
    "Delay an expression until its value is read. Track the cells it reads and cache the result until an input changes. In .moi, `@clicks` is short for `(reactive/get clicks)`."
    "A read-only computed cell." "(@ doubled (* 2 (reactive/get clicks)))")
   (defmemo (("name" "[parameters ...]" "body ...") ("name" "docstring" "[parameters ...]" "body ..."))
    "Define a memoized view. Use `[name default]` for trailing optional parameters. Arguments and reactive reads determine when the body runs. The default key is the name. Use `view/keyed` for repeated siblings."
    "A procedure that returns a deferred UI element." "(@ counter []\n  (ui/text (number->string (reactive/get clicks))))")
   (defevent (("name" "[model message]" "(on (tag payload ...) => result)" "..." "(else => fallback)"))
    "Handle an event by tag and payload. The optional `when` guard runs after matching. Write `=>` before the body, :name for a literal and _ to ignore a value. Finish with `else` for unhandled events."
    "A procedure returning the next model, optionally with effects." "(@ update [count event]\n  (on (add n)\n    when (positive? n)\n    => (+ count n))\n  (else => count))")
   (bind (("[[pattern value] ...]" "body ..."))
    "Bind names by matching list, vector or named field patterns. Each input is evaluated once."
    "The result of the body." "(@ [[(list x y) '(3 4)]] (+ x y))")
   (if-let (("[pattern value]" "then" "else"))
    "Evaluate the value once. Bind the pattern only in the truthy branch."
    "The result of the selected branch." "(@ [task (find pending? tasks)] task.title \"Done\")")
   (when-let (("[pattern value]" "body ..."))
    "When the value is truthy, bind its pattern and evaluate the body."
    "The body's result when the value is truthy." "(@ [task (find pending? tasks)] (display task.title))")
   (-> (("value" "steps ..."))
    "Insert the preceding result as the first argument of each call."
    "The last result." "(@ 4 (+ 2) (* 3))")
   (->> (("value" "steps ..."))
    "Insert the preceding result as the last argument of each call."
    "The last result." "(@ tasks (filter pending?) (map task-title))")
   (as-> (("value" "name" "steps ..."))
    "Bind the previous result to the given name in each step. Place it anywhere in the expression."
    "The last result." "(@ 3 n (+ n n) (list n n))")))
