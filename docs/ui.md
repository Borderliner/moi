# Declarative UI

For `.moi` applications, [views with named properties](views.md) offer shorter forms for common controls and layouts. This guide covers the underlying constructors and the full interaction API.

Use `(prefix (moi container) container/)` in applications. Headless tests can import `(prefix (moi container tree) tree/)` to work without SDL. A view returns one immutable element. Use ordinary Scheme functions to compose elements and pass data down from your model. Events travel back to the same update function as timers and effects. [Memoized components](reactive.md#memoized-ui) can also track local signals and update independently.

```scheme
(define (view count)
  (container/inset 'page 20
    (container/column 'counter 12 'center
      (container/spacer 'top)
      (container/label 'value (format "Count  ~a" count))
      (container/button 'add "Add one" '(increment))
      (container/disabled (zero? count) (container/button 'clear "Reset" '(reset)))
      (container/spacer 'bottom))))
```

## Modifiers, components and lists

These forms work in both `(moi container)` and the SDL-free `(moi container tree)`.

```scheme
(container/define-component (task-title key title [locked? #f])
  (container/with ([container/disabled locked?]
            [container/on-submit (list 'save key)])
    (container/field key "Task name" title
      (lambda (text) (list 'rename key text)))))

(define (task-list tasks)
  (container/for (container/column 'tasks 8 'center) ([task tasks])
    (task-title (car task) (cdr task))))
```

- `container/with` expands to ordinary nested calls. The first modifier is outermost. Each receives the element as its last argument. An empty modifier list returns the element. Keep modifier arguments pure, since Scheme leaves procedure argument evaluation order unspecified.
- `container/define-component` defines a procedure that checks its result is one UI element. Optional positional arguments follow required ones. Omitted defaults run left to right and can use earlier arguments. The returned element keeps its own key and gains no wrapper node.
- `container/for` appends the mapped elements to the parent arguments using `apply`. It accepts one or more equal-length lists, in parallel. Use the item ID for the child key so reordering preserves focus. Empty lists produce a parent with no additional children. The usual sibling-key checks apply.

## Layout and identity

Use `row key gap alignment children ...`, `column key gap alignment children ...`, `stack key horizontal vertical children ...` or `inset key padding child`. Children follow the [layout constraints](layout.md). The root fills the supplied area. Inset centers its child. Use `(container/size width height element)` to change any child's constraints. A spacer fills spare space.

Every element has a key unique among its siblings. Keep keys stable when sorting, such as a contact ID instead of the row index. Reconciliation matches parent, key and element kind. A surviving node keeps its ID. Replacing the kind, reparenting or removing and reinserting a node creates a fresh ID. Reusing the same description with unchanged bounds and enabled state also reuses its arranged subtree.

## Scrolling and virtualized lists

Use `scroll-view` for a small group of controls. It measures the content along one axis and clips it to the viewport. Vertical is the default.

```scheme
(container/scroll-view 'settings
  (container/column 'options 8 'start
    (container/label 'heading "Preferences")
    (container/checkbox 'sounds "Sounds" sounds? '(toggle-sounds))
    (container/size #f 48 (container/scroll-view 'palette 'horizontal
      (container/row 'swatches 8 'center
        (container/size 180 48 (container/button 'day "Day" '(theme day)))
        (container/size 180 48 (container/button 'night "Night" '(theme night))))))))
```

Give horizontal items an explicit width and constrain nested viewports with `container/size` when the parent cannot infer the desired height. Controls keep their natural height in a vertical column. A flex spacer fills spare space.

For long lists use a fixed-height `lazy-column`. The [10,000-row example](../examples/list.moi) builds a button for each visible row plus up to two rows on either side. Use a vector for indexed access or a list, which moi copies into a vector when creating the description. Treat the data as immutable.

```scheme
(container/lazy-column 'messages messages message-id
  (lambda (item)
    (container/button 'open (message-title item) (list 'open (message-id item))))
  52)
```

The last argument is the row height in logical units, defaulting to 56. The key procedure supplies the row’s root key. Use a unique item ID independent of the current order. Overlapping rows retain their IDs. Rows outside the buffer unmount, so store edits in your model. The row procedure should be pure.

- Drag to scroll. Crossing the drag threshold transfers capture from the pressed control to the innermost matching viewport that can move. A perpendicular gesture can reach an outer viewport. Content follows your finger directly. Faster flicks coast farther, and successive quick flicks in the same direction build speed. Reverse direction or tap to stop the previous momentum. Reduced motion suppresses flings and elastic edges.
- The wheel and trackpad scroll the viewport under the pointer. A wheel notch in a lazy column moves two rows, capped at 144 logical units or seven eighths of the viewport. Whole steps ease into position. Fractional input and reduced motion move immediately. Tab reveals focused controls. Use the arrows, Home, End, Page Up or Page Down to scroll. Android exposes forward and backward scroll actions. The Windows pane’s default action pages forward or back at the end.
- Positions survive reconciliation under a stable key. Wrap a description in `(container/scroll-to offset revision element)` or `(container/scroll-by delta revision element)` to apply a command when it mounts or its revision changes. Increment the revision for each request. Positions clamp to the available range.
- In headless tests, read `(container/scroll-position node)` and `(container/scroll-limit node)`. Use `(container/scroll-to! tree node offset)` or `(container/scroll-by! tree node delta)` on a mounted viewport. Look up the current node again after the visible range changes.
- `container/node-bounds` gives the full, translated rectangle. `container/node-visible-bounds` intersects it with all enclosing scroll viewports. Painting, hit testing and accessibility use the clipped area. Only visible controls, labels and scrollable viewports appear in `container/semantics`.

## Drawing a control in local coordinates

Use a start-aligned stack and `container/at` to position a control. The offset is
relative to its normal layout position. `container/paint-local` moves the drawing
origin to its top left for the duration of the body. The control keeps its
key, hit target, keyboard handling and accessible name.

```scheme
(container/at 16 24 180 44
  (container/paint-local [tree node w h] (container/button 'open title '(open))
    (let ([color (case (container/interaction tree node)
                   [(pressed focus hover) #x64d6b3] [else #xffffff])])
      (c/label 8 10 16 color (c/fit-text title 16 #f (- w 16))))))
```

`container/interaction` returns the dominant state in priority order, `disabled`,
`pressed`, keyboard `focus`, `hover` or `idle`. Use `(container/root-animation tree 'night)`
to sample a channel defined with `container/animate` on the root. Local painting
doesn't clip shadows or strokes. Add a canvas clip when you need one.

`(c/fit-text text size font width)` accepts a final optional font weight.
It preserves the full string when it fits, otherwise it removes whole
grapheme clusters and adds an ellipsis. It returns an empty string when
there is no room for the ellipsis. Keep the original text in the model
and in accessible names.

## Headless inspection

Use `(container/make-tree)` for a new independent tree and `(container/reconcile! tree (view model) bounds)` to update it. `(container/nodes tree)` lists nodes in paint order. `(container/semantics tree)` lists labels and controls in reading order. Inspect them with `node-id`, `node-key`, `node-role`, `node-name`, `node-value`, `node-bounds`, `node-enabled?` and `node-selected?`. Disabled containers disable their descendants. The tree owns interaction state. The application owns the values displayed by fields and checkboxes.

## Text boundaries

Import `(moi text)` to work with user-perceived characters. The functions take Scheme string indices. `grapheme-breaks` returns all boundary indices, including zero and the length. `previous-grapheme` and `next-grapheme` return the adjacent boundary and stop at either end. `text-direction` returns `rtl`, `ltr` or `neutral` based on the first strong character.

```scheme
(import
  (chezscheme)
  (moi text))
(grapheme-breaks "سَ👩🏽‍💻")    ; (0 2 6)
(grapheme-count "سَ👩🏽‍💻")     ; 2
(previous-grapheme "سَ👩🏽‍💻" 6) ; 2
(text-direction "۱. سلام")    ; rtl
```

The tables implement [Unicode 17 extended grapheme boundaries](https://www.unicode.org/reports/tr29/tr29-47.html#Grapheme_Cluster_Boundaries). Regenerate them and the conformance cases with `pwsh -File tools/unicode.ps1`. The [Unicode data notice](../UNICODE-LICENSE.txt) ships in `NOTICES.txt`.

## Controls and editing

- `(container/button key name message)` sends the message once on release inside the button, keyboard activation or an accessibility action. Use `(container/selected flag element)` for a selected option and `(container/disabled flag element)` to disable interaction.
- `(container/checkbox key name checked? message)` sends a message on activation. Update the boolean in your model to change the check.
- `(container/field key name text on-change)` is a controlled single-line field. The name is its accessible label. The procedure receives the proposed string and returns an event, for example `(lambda (s) (list 'rename s))`. Store the string in your model. Composing text stays local until committed.
- `(container/text-area key name text on-change)` adds soft wrapping and line breaks. Enter starts a new line. Ctrl+Enter submits.
- Tab and Shift+Tab traverse enabled controls in tree order and wrap. Enter or Space activates a focused button or checkbox. Removing or disabling the focused element releases focus.

### Text editing

The [editor example](../examples/editor.moi) includes a Persian and Arabic note, a validated email address, a number and a password. Run `./moi.ps1 run examples/editor.moi -Target windows` or build it for Android.

```scheme
(container/validation-error (and (not (memv #\@ (string->list address)))
                          "Include @ in the email address")
  (container/input-mode 'email
    (container/on-submit '(send)
      (container/field 'address "Email" address (lambda (s) (list 'address s))))))
```

`input-mode` accepts `text`, `number`, `email` or `password` on a single line. Modes request an appropriate keyboard. Validate values in your update procedure, especially after pasting. Use `validation-error` with a nonempty message to display an error, include it in the accessible name and block submission. Pass `#f` to clear it.

Password fields show a bullet per grapheme, disable copy, cut and history, and mask the value in node inspection, accessibility and composition. Your application still owns the original string. Keep it out of logs, persisted drafts and developer snapshots.

| Action | Touch or pointer | Keyboard |
| --- | --- | --- |
| Place or extend a selection | Tap, drag or adjust either handle | Arrows, Home, End and Shift |
| Select a word | Hold for half a second and release | |
| Select all, copy, cut, paste | Use the selection menu | Ctrl+A, Ctrl+C, Ctrl+X, Ctrl+V |
| Undo or redo | Hold to open the menu | Ctrl+Z, Ctrl+Y or Ctrl+Shift+Z |

History belongs to the focused field and resets on blur to another control or an external value replacement. It retains up to 64 edits within a 262,144-character budget in each direction. Accept the proposed value in the next model to preserve it. Put a tall form in a `scroll-view` so the focused field can move above a keyboard.

`(container/direction 'rtl element)` reverses row placement, mirrors horizontal start and end alignment and right-aligns field contents. The setting is inherited. Override it with `'ltr` or restore automatic text alignment with `'auto`. Text shaping and visual cursor positions come from DirectWrite and Android system layouts. The `(moi text)` library provides `text-direction`, `grapheme-breaks`, `grapheme-count`, `previous-grapheme` and `next-grapheme`. Boundaries are Scheme string indices. A composed emoji can occupy several indices.

In headless tests use `(select start end)`, `(place index)`, `(place index shift)`, `(paste "text")` or `(key right shift)`. `(container/selection tree)` returns the ordered start and exclusive end as a pair. `(container/selected-text tree)` returns `#f` for an empty selection or a password. Headless movement uses logical lines and their first strong character. The host also accounts for soft wraps and mixed-direction runs.

## Pointer gestures and tests

Wrap an element in `(container/gestures handler element)` to receive gesture data. Return an application event or `#f`. A movement of more than eight logical units starts a drag. The original element keeps capture outside its bounds. The handler receives `(drag x y dx dy)` and `(drag-end x y dx dy)` with total displacement. A release after at least half a second produces `(long-press x y)`. A short tap on a custom canvas produces `(tap x y)`. Buttons and checkboxes use their regular activation message for taps. Native cancellation sends `(cancel)`. Removing a captured element drops the capture.

Use [`moi:event-case`](runtime.md#matching-messages) to name the coordinates. For example, [Daybreak](../examples/daybreak/day/sheets.moi) dismisses its sheet on a downward drag. The app chooses the threshold. [Sona](../examples/sona/sona/view.moi) uses `(- x dx)` to keep a drag on its starting side even when it crosses the middle.

```scheme
(container/gestures
  (lambda (event)
    (moi:event-case event
      [(drag-end x y dx dy) (and (> dy 48) '(back))]
      [else #f]))
  surface)
```

In tests, `(container/input! tree event)` returns a message or `#f`. Pass `(down x y time)`, `(move x y time)`, `(up x y time)` with seconds, `(hover x y)`, `(cancel)`, `(key tab)`, `(key backtab)`, `(text "…")`, `(compose "…")`, `(focus id)` or `(activate id)`. Inspect `focused`, `hovered`, `pressed`, `composition` and `cursor` on the same tree. Reconcile again after applying a message to the model.

## Running a view

Import `(prefix (moi container) container/)` and use `(container/run initial update view)`. An optional fourth procedure receives the same failure record as `moi:run`. Input processing can report the phase `input`. The [form example](../examples/form.moi) runs with `./moi.ps1 run examples/form.moi -Target windows`. The UI uses the responsive canvas and fits the root into the safe area.

A new model builds a new description. Resizing reuses the description and recalculates bounds. Changes to focus, hover, pressed state and composition repaint the current tree. Use immutable models and return the same object for an unchanged model. One primary pointer is captured at a time. Pausing cancels capture, closes the software keyboard and preserves valid focus for resume. The original `moi:run` still receives a tap on pointer down.

## Motion

Use [transitions, springs and scalar animations](motion.md) to move controls or animate a custom painter. The UI runner handles frame timing, interruption and reduced motion.

## Styling

The [design system](themes.md) provides Night, Day and High Contrast. Wrap an element with `(container/themed theme element)` to replace the appearance of an entire branch. `container/type-style` changes its type role. Use `container/surface` for a padded panel.

`(container/paint painter element)` replaces the element's drawing while keeping layout, interaction and semantics. The procedure takes the tree and arranged node. Call `(container/default-paint tree node)` to retain the built-in appearance. `(container/canvas key painter)` adds a decorative drawing with no control role. Use a button with custom paint for an interactive illustration. Painters draw with absolute [canvas coordinates](canvas.md), clipped to the node bounds. Children paint after their parent. Disabled controls draw at half opacity. Provide a visible focus indicator and pressed state in custom control painters.

## Compact controls and local styling

`(container/checkmark key name checked? message)` draws just the check mark and
keeps the checkbox role, name and state. `(container/icon-button key icon name message)`
uses the standard button hit area, focus and activation behavior. The built-in
icons `star`, `plus` and `close` have default names Favorite, Add and Close
when `name` is `#f`. Supply a localized name or pair an SVG asset path with
a required name. Wrap a toggle in `container/selected` to expose its state. Compact
icons keep their full hit area and show a background on selection, keyboard
focus, hover or press.

`(container/typography size weight color label)` accepts a numeric size or type token,
a [font weight](canvas.md), and an RGB value or color token. `primary` resolves
to the theme accent. Pass `#f` for any unchanged value. Use
`(container/corner-radius radius element)` on surfaces or controls with a number
or radius token. Tokens follow the closest theme at layout and paint time.
`(container/keyed id element)` changes the root key without adding a node.

## Accessibility

On Windows the SDL window exposes simple [Microsoft Active Accessibility children](https://learn.microsoft.com/en-us/windows/win32/winauto/how-to-handle-wm-getobject). On Android the surface exposes virtual children through [AccessibilityNodeProvider](https://developer.android.com/reference/android/view/accessibility/AccessibilityNodeProvider). Labels, buttons, checkboxes and fields supply names, roles, positions and states. The OS can request focus or activation. Both operations resolve a stable node ID on the SDL thread. Disabled or removed nodes ignore queued actions. The bridges expose a flat reading order. Group navigation, accessibility text ranges, dictation and direct replacement of field contents by assistive services are outside this version.

Use `pwsh -File tests/access.ps1` on Windows to exercise accessible names, roles, focus, checked state, text input and activation against a separate build of the form. It runs only the test executable it builds. The checks exercise platform APIs. Manual testing with screen readers remains important.

On Android, the responsive UI uses the space above the software keyboard when the OS reports an overlay. Dismissing it restores the full safe area. You can run `pwsh -File tests/ui-android.ps1 -Serial emulator-5582 -ExpectKeyboard` on the dedicated Android 11 emulator. This builds a temporary project and tests the virtual nodes, typing, keyboard layout, Tab navigation, checkbox, dragged release and Reset. The test removes its own package and leaves the x86-64 build output pointing to the fixture. Run `./moi.ps1 build -Target x86_64` to build the demo again. Omit `-ExpectKeyboard` on emulators configured with a hardware keyboard.

## Responsive views and editor actions

Use `(container/inert #t content)` behind a modal sheet. It keeps the original appearance while excluding the subtree from hit testing, focus and the accessibility tree. A single overlay can dim the whole scene. Use `container/disabled` for visibly unavailable controls.

For custom button painters, show the keyboard focus cue when both `(container/focus-visible? tree)` and `(eq? node (container/focused tree))` hold. A pointer press clears the cue. Text fields can still show the cursor whenever they have focus.

`(container/run-sized initial update view)` calls `(view model safe-area)` again when the available bounds change, including software keyboard changes. It also accepts the optional error handler supported by `container/run`.

Use `(container/run-viewport initial update view)` for artwork that extends under the system bars. It calls `(view model viewport safe-area)` and lays out the root across the entire viewport. Both rectangles use logical coordinates. Draw backgrounds and overlays to the edges and keep interactive content clear of cutouts, gesture regions and the keyboard. Painters entirely outside the viewport are skipped.

`(container/system-bars! dark-status? dark-navigation?)` requests dark icons for each true argument. It opts into transparent system bars on Android 11 and later, uses contrasting solid bars on older Android versions and has no effect on Windows. The host ignores repeated requests for the same appearance.

On Android 11 and later, the edge-to-edge host accounts for the keyboard once through the safe area. Android Back can hide the keyboard without clearing the field. Tapping the field again reopens the keyboard. Test this on a dedicated emulator with `pwsh -File tests/ui-android.ps1 -Serial emulator-5584 -ExpectKeyboard -Viewport`.

Wrap a field in `(container/on-submit '(save) field)` to submit with Enter. `(container/autofocus control)` focuses the first newly mounted, enabled control requesting focus. Reconciliation of a surviving control leaves its focus alone. On the root, `(container/on-back '(close) root)` handles Escape and Android Back while the editor is open. Remove that modifier to restore normal platform behavior. A root `(container/on-wheel handler root)` receives a vertical scroll delta, positive for up, and returns a message or #f. A handler that requires three arguments receives `(dy x y)` in viewport coordinates when the pointer location is available.
