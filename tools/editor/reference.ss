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
    "Edit a single line of text. Supply the current string and a procedure that takes the proposed string and returns an event. Store the new value in your update function. Add (leading element) or (trailing element) for in-field actions."
    "A text field element." "(@ \"Name\" (value user.name)\n   (on-change (fn [s] (list 'rename s))))")
   (row (("[(options ...)]" "children ..."))
    "Arrange elements horizontally. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Give repeated siblings distinct keys."
    "A row element." "(@ (options (gap :md))\n  (%text \"Draft\") (%spacer)\n  (%button \"Save\" (on-click '(save))))")
   (column (("[(options ...)]" "children ..."))
    "Arrange elements vertically. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Give repeated siblings distinct keys."
    "A column element." "(@ (options (gap 12) (align :start))\n  (%text \"Today\")\n  (%button \"Add\" (on-click '(add))))")
   (spacer (("properties ..."))
    "Take up unused space in a row or column. Add a key when several spacers are siblings."
    "A flexible spacer element." "(@ (key :above))")
   (card (("child" "properties ..."))
    "Wrap one child in a themed surface. Padding defaults to `:lg`. The finish can be `:solid` or `:glass`."
    "A surface element." "(@ (%text \"Summary\") (padding 16) (corner-radius 20))")
   (component (("element" "properties ..."))
    "Apply properties to the root of an existing element, keeping its children and avoiding an extra layout node."
    "The modified element." "(@ (task-card task) (key task.id) (animate :spring))")
   (each (("[item items]" "(key id)" "child"))
    "Build one child per list item inside a row or column. Use a stable, unique ID so focus and animations follow items when reordered."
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
    "Define a component. Put required arguments before optional `[name default]` arguments. Return one element from the body."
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
