# Controls

Run `moi run examples/reading.ss -Target windows` or build the same [reading log](../examples/reading.ss) for Android. It keeps two independent counts and swaps themes while preserving the selected unit.

## Connect a value to a view

Import `(moi ui)` with the prefix `ui:`. Each interactive element has a stable key, a readable name, and a message or message constructor. Apply the message to your model or signal, then provide the new value to the next view.

```scheme
(ui:column 'reading 8 'center
  (ui:switch 'theme "Dark theme" dark? '(toggle-theme))
  (ui:row 'units 6 'center
    (ui:radio 'pages "Pages" (eq? unit 'pages) '(unit pages) 'units)
    (ui:radio 'minutes "Minutes" (eq? unit 'minutes) '(unit minutes) 'units))
  (ui:slider 'read "Read today" amount 0 goal 1
    (lambda (n) (list 'amount n)))
  (ui:progress-bar 'goal "Daily goal" (/ amount goal)))
```

| Constructor after key and name | Behavior |
| --- | --- |
| `ui:switch checked? message` | Tap, Space or Enter requests a toggle. The thumb follows the checked value and respects reduced motion. |
| `ui:radio checked? message [group]` | Give related options a common group identifier unique to the mounted screen. Arrow keys move focus and select the next enabled option, wrapping at either end. Keep the selection in the model. |
| `ui:slider value low high step change` | Use finite values, increasing endpoints and a positive step. A tap or horizontal drag maps to the nearest tick. Arrows move by one tick, Page Up and Page Down by ten. Home and End reach the endpoints. |
| `ui:progress-bar fraction` | Show a read-only value from zero to one. The indicator appears in the accessibility tree and stays out of the tab order. |
| `ui:choice text expanded? message` | Display a selected string and announce a combo box. The message opens or closes your list of options. |

Use `ui:direction` with `'rtl` to reverse the slider and horizontal arrow keys. A vertical swipe starting on a slider can still scroll a parent viewport. A horizontal drag keeps control of the slider when the pointer leaves it.

## Custom appearances

Wrap a control in `(ui:paint painter element)`. The painter receives the tree and mounted node. It can read `ui:node-value`, `ui:node-selected?` and `ui:node-theme`. For a slider, `ui:node-range` returns `(low high step)` and `ui:slider-track` returns the same bounds used for hit testing. Draw a visible focus indication when `ui:focus-visible?` applies. The control keeps its role, input handlers, name and disabled state.

Android exposes a switch, radio button, seek bar, progress bar or spinner, with range values where appropriate. Windows exposes the corresponding MSAA roles, including a check button for the switch. Assistive clients can set the slider value on either platform. The reading log demonstrates each range changing in response to input.
