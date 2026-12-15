# Controls

Run `moi run examples/reading.moi -Target windows` or build the same [reading log](../examples/reading.moi) for Android. It keeps two independent counts and swaps themes while preserving the selected unit.

## Connect a value to a view

Import `(moi container)` with the prefix `container/`. Each interactive element has a stable key, a readable name, and a message or message constructor. Apply the message to your model or signal, then provide the new value to the next view.

```scheme
(container/column 'reading 8 'center
  (container/switch 'theme "Dark theme" dark? '(toggle-theme))
  (container/row 'units 6 'center
    (container/radio 'pages "Pages" (eq? unit 'pages) '(unit pages) 'units)
    (container/radio 'minutes "Minutes" (eq? unit 'minutes) '(unit minutes) 'units))
  (container/slider 'read "Read today" amount 0 goal 1
    (lambda (n) (list 'amount n)))
  (container/progress-bar 'goal "Daily goal" (/ amount goal)))
```

| Constructor after key and name | Behavior |
| --- | --- |
| `container/switch checked? message` | Tap, Space or Enter requests a toggle. The thumb follows the checked value and respects reduced motion. |
| `container/radio checked? message [group]` | Give related options a common group identifier unique to the mounted screen. Arrow keys move focus and select the next enabled option, wrapping at either end. Keep the selection in the model. |
| `container/slider value low high step change` | Use finite values, increasing endpoints and a positive step. A tap or horizontal drag maps to the nearest tick. Arrows move by one tick, Page Up and Page Down by ten. Home and End reach the endpoints. |
| `container/progress-bar fraction` | Show a read-only value from zero to one. The indicator appears in the accessibility tree and stays out of the tab order. |
| `container/choice text expanded? message` | Display a selected string and announce a combo box. The message opens or closes your list of options. |

Use `container/direction` with `'rtl` to reverse the slider and horizontal arrow keys. A vertical swipe starting on a slider can still scroll a parent viewport. A horizontal drag keeps control of the slider when the pointer leaves it.

Wrap a slider in `(container/slider-preview preview slider)` to defer an expensive operation such as seeking in a movie. During a drag, `preview` receives the latest tick, or `#f` on cancellation or loss of window focus. Display that temporary value until release. The slider’s normal change callback receives the final tick once, even if the preview already shows it. Taps, keyboard input and accessibility actions still use the normal callback directly.

## Custom appearances

Wrap a control in `(container/paint painter element)`. The painter receives the tree and mounted node. It can read `container/node-value`, `container/node-selected?` and `container/node-theme`. For a slider, `container/node-range` returns `(low high step)` and `container/slider-track` returns the same bounds used for hit testing. Draw a visible focus indication when `container/focus-visible?` applies. The control keeps its role, input handlers, name and disabled state.

Android exposes a switch, radio button, seek bar, progress bar or spinner, with range values where appropriate. Windows exposes the corresponding MSAA roles, including a check button for the switch. Assistive clients can set the slider value on either platform. The reading log demonstrates each range changing in response to input.

## Search, options and dates

Import `(prefix (moi controls) ctl:)` for controls composed from ordinary UI elements. Their input arguments represent the current state. Message constructors should be pure because the view can call them while building an action.

```scheme
(ctl:search-field 'query "Search notes" text (lambda (s) (list 'query s)))
(ctl:dropdown 'place "Room" '((a . "Atrium") (b . "Balcony"))
  place open? '(toggle) (lambda (key) (list 'choose key)))
(ctl:date-picker 'day "Visit" '(2024 2 29) (lambda (ymd) (list 'date ymd)) 1)
(ctl:time-picker 'clock "Start" 570 (lambda (minutes) (list 'time minutes)))
```

- A nonempty search field includes a clear button that sends the empty string. The field keeps its identity as the button appears. See [Folio](../examples/folio/folio/view.moi).
- The dropdown requires a unique key for each nonempty label and a selected key present in the list. Update `open?` in response to the toggle and close it on selection. A short list opens inline. Longer lists scroll within the dropdown.
- The date picker uses a Gregorian `(year month day)` list, years 1 through 9999 and English weekday and month labels. The optional week start ranges from 0 for Sunday to 6 for Saturday. Moving to another month selects the same day or the last available day. A date represents a civil day without any time zone conversion.
- The time picker edits whole minutes since midnight, from 0 to 1439, using independent hour and minute sliders. 570 displays as 09:30.

Use `container/text-button` for a borderless button with the same arguments and semantics as `container/button`. It shows its background on hover, press, keyboard focus or selection. Use `container/accessible-name` on short buttons such as an arrow or day number. The name appears in the platform accessibility tree while the visible caption stays compact. Read it with `container/node-accessible-name`. Place tall pickers in a vertical `container/scroll-view` on small screens.

## Responsive layouts and overlays

[Studio](../examples/studio.moi) is a rehearsal planner that combines a calendar, room grid, time picker and confirmation flow. Run `moi run examples/studio.moi -Target windows` and resize the window. Pass the available content width after padding. Use `container/run-viewport` for edge-to-edge sheets. Size the page controls from the safe area and let the overlay cover the viewport. For a layout contained entirely in the safe area, use `container/run-sized`.

```scheme
(ctl:split-view 'panes width 640 12 calendar details)
(ctl:grid 'rooms width 146 104 8 room-buttons)
(ctl:card 'summary 16 content)
```

`split-view` places equal panes side by side at or above the breakpoint and stacks them below it. Give the split a height when using it inside a vertical scroll view. `grid` chooses a column count from the available width, minimum cell width and gap. Its height follows the row count and cell height. Both keep the same keyed children through reflow. Cell contents are centered and constrained to their cell. Apply `(container/size #f #f child)` to fill it. `card` adds a solid themed surface with optional padding.

Use `(ctl:tabs key items current choose)` for a row of destinations. `ctl:navigation-bar` adds a padded surface. Both take the same key and label pairs as a dropdown. Use [the navigation model](navigation.md) for per-tab history and restoration.

```scheme
(ctl:drawer 'side page (and menu-open? (container/size 264 #f menu)) '(close) 'left)
(ctl:dialog 'prompt page (and asking? (container/size 300 200 prompt)) '(close))
(ctl:bottom-sheet 'review page (and reviewing? (container/size #f 220 summary)) '(close))
```

Keep the wrapper mounted and supply `#f` while closed. The page stays mounted and becomes inert when a panel opens. The drawer uses a physical `'left` or `'right` edge, independent of text direction. Escape, Android Back and a scrim tap send the dismissal message. Include a visible close action in the panel. The wrappers share the implementation in `(moi navigation ui)`.

For a sheet that reaches under Android's gesture bar, use `container/run-viewport` and put the safe area inside the overlay. `safe-content` sizes the page to the safe rectangle and forwards Back and wheel actions. `sheet-panel` takes the desired content height, adds a themed background and reserves space for the system bars.

```scheme
(define (view model screen safe)
  (ctl:bottom-sheet 'review
    (ctl:safe-content 'page safe (page model))
    (and (open? model)
         (ctl:sheet-panel 'panel screen safe 180 (actions model)))
    '(close)))
```

## Loading and feedback

```scheme
(ctl:loading 'results (and pending? "Opening notes…")
  (lambda () (results-view model)))

(ctl:tooltip "Show the selected date and room"
  (container/button 'review "Review" '(review)))

(ctl:toast 'notice "Restored")
(ctl:snackbar 'notice "Archived" "Undo" '(undo))
```

`loading` displays a status label and three placeholder shapes while its status is a string. The placeholders stay out of the accessibility tree. Passing `#f` builds the content and forwards its Back and wheel handlers. Use `(ctl:skeleton key height)` for individual placeholders in a custom layout.

Keep tooltips short. A hint appears near its control on hover, keyboard focus or pointer press. It is also part of the accessible name. The tooltip takes no focus.

Place a toast or snackbar last in a bottom-aligned stack to show it over content. Both consume taps on the notice while allowing interaction elsewhere. Set their lifetime in the model. Studio uses keyed `after` timers to clear notices, replacing an earlier dismissal when another action arrives. Keep essential actions available elsewhere or keep the notice mounted until dismissed. Reduced motion skips the entry slide.
