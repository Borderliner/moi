# Views with named properties

Import `moi/ui` for concise view expressions. Use `moi/view` to run the
app and to access the [layout and runtime API](ui.md). Both libraries build the same
elements, so a view written with one can be a child of the other.

For an Android SDK widget, place a sized [`view/native-view`](native-views.md) directly among these children. Put `view/native-dock` in a root stack for a measured footer. Choose a fallback when `(view/native-views?)` is false.

Try [Tasks](../examples/tasks) for a runnable side-by-side comparison. When an element needs to keep focus or animate across a list reorder, use its stable task ID as the key. Use [signals](reactive.md) for independent updates and [motion](motion.md) for transitions.

In applications written for 0.35–0.37, replace `(prefix (moi container) container/)`
with `moi/view` and use `view/` at call sites. In 0.34 and earlier, the positional
library was `(moi ui)` and the named-property library was `(moi views)`.
Use `moi/view/tree` in headless tests. The old container and tree names remain
available to existing apps and pinned packages. In Scheme libraries use
`(prefix (moi ui) ui/)` and `(prefix (moi view) view/)`.

```scheme
(import
  moi/ui
  moi/view)

(defevent update [count event]
  (on (add)
    => (+ count 1))
  (else => count))

(defview view [count]
  (view/inset :page 16
    (ui/column (options (gap :md))
      (ui/spacer)
      (ui/text (format "Count ~a" count) (font-size :title) (color :primary))
      (ui/button "Add one" (on-click '(add)))
      (ui/spacer))))

(view/run 0 update view)
```

Each property takes one expression. Spelling errors, repeated properties and
missing required properties fail during expansion. A property name is local
to its form, so `(key task.id)` needs no imported `key` function. A value
expression runs once when the view is built. Keep those expressions pure.
Buttons and checkboxes take messages. The text field takes a procedure that
constructs a message from the proposed text.

## Choose a form

| Form | Arguments and properties |
| --- | --- |
| `ui/card` | One child, then optional `padding` (default `:lg`), `corner-radius` and `finish` (`:solid` or `:glass`). |
| `ui/row`, `ui/column` | Children, optionally preceded by `(options (gap :sm) (align :center))`. The example shows both defaults. Put group properties in `options` so arbitrary child expressions stay unambiguous. |
| `ui/text` | A string, then optional `font-size`, `font-weight` and `color`. |
| `ui/spacer` | Takes the available space alongside other flexible children. |
| `ui/checkbox` | Requires `checked` and `on-change`. Use `name` for an accessible label. The default is “Complete task”. |
| `ui/button` | A visible label and a required `on-click`. |
| `ui/icon-button` | A built-in symbol or SVG asset path and a required `on-click`. Supply `name` for an asset. `:star`, `:plus` and `:close` default to “Favorite”, “Add” and “Close”. |
| `ui/field` | An accessible label, `value` and `on-change`. |
| `ui/component` | One existing element. Apply properties to its root, without adding an extra node. |

All these forms accept `key` and `animate`. Controls and `ui/component`
accept `disabled` and `corner-radius`. Buttons and `ui/component` also take
`selected`. For repeated icon controls, include the item title in each name
so assistive technology can tell the actions apart.

Use theme tokens for size, color, spacing and radius. `:primary` follows the
theme accent. Local sizes and radii can also be numbers, and colors can be
RGB integers. Font weights are `:normal`, `:medium`, `:semibold` and `:bold`.
See [themes](themes.md) and [native text](canvas.md).

## Keep identity stable

In moi 0.67 and later, omit keys for static children of `ui/row` and
`ui/column`. The compiler counts unkeyed occurrences of each constructor
within that parent. Renamed imports work too. Each key becomes a private
symbol constant. No ID generator runs while drawing a frame.

```scheme
(ui/row
  (ui/text "Subtotal")
  (ui/spacer)
  (ui/text amount))
```

Changing the amount or inserting a button leaves both labels in their
original slots. Each branch of a direct `if` has its own slots, so switching
branches cannot move focus into a different control. Explicitly keyed
siblings and `ui/each` consume no slots. An ordinary symbol or string such
as `"text#0"` stays distinct from a generated key with the same display name.

**Give an element an explicit key when its identity must follow data.**
Inserting another unkeyed label before the amount changes its occurrence.
If that matters, use `(ui/text amount (key :amount))`. The same rule applies
to fields that should keep focus when moved. Use explicit keys for test
selectors and persistent item IDs for collections. Duplicate explicit keys
among siblings are errors, including collisions between a list and a static child.

```scheme
(defview task-list [tasks move?]
  (ui/column (options (gap 12))
    (ui/each [task tasks] (key task.id)
      (ui/component (task-card task)
        (animate (and move? :spring))))))
```

`ui/each` in a row or column splices a list of children. It requires a key
expression and assigns that key to the root returned for each item. Use a
persistent item ID. A list index changes meaning when an item moves.

A `defview` whose body is one unkeyed `ui/` constructor can also repeat
directly in a row or column. Its name identifies the kind of child.
`ui/component` forwards the child's identity unless you override it.
Helpers that return an arbitrary element, memoized views and positional
`view/` constructors keep their own keys. If two such results share a
key, override one with `(ui/component (badge task) (key :preview))`.
Keep the parent and element kind stable to preserve mounted state.

**Upgrading from 0.66 or earlier.** If a test or handler used a constructor
symbol such as `:button` to find an unnamed node, add `(key :button)` to
that control. Treat automatic keys returned by `view/node-key` as opaque.
The [inspector](development.md) displays their origin and readable names.

`:spring` selects the theme's `:bounce` curve. You can also pass a motion
token, a [curve](motion.md) or `#f` to turn the transition off. Retargeting
starts from the current position. Reduced motion settles immediately.

## What Chez compiles

```scheme
(ui/text task.title (key :title) (font-size 16) (font-weight :medium))
;; Equivalent with moi/view/tree
(tree/typography 16 :medium #f (tree/label :title task.title))
```

Named properties keep the title next to its style and give the omitted
color a default. Explicit constructors expose every argument for code that
builds elements programmatically. The [expansion test](../tests/views.ss)
uses fixed inputs for an entire card, expands both forms in one Chez
environment and compares the results with `equal?`. Both produce the same
calls, including the spring token, with no runtime property parser.
