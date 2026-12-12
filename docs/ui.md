# Declarative UI

Import `(prefix (moi ui tree) ui:)` to build and test a UI without SDL. A view returns one immutable element. Use ordinary Scheme functions to compose elements and pass data down from your model. Events travel back to the same update function as timers and effects.

```scheme
(define (view count)
  (ui:inset 'page 20
    (ui:column 'counter 12 'center
      (ui:spacer 'top)
      (ui:label 'value (format "Count  ~a" count))
      (ui:button 'add "Add one" '(increment))
      (ui:disabled (zero? count) (ui:button 'clear "Reset" '(reset)))
      (ui:spacer 'bottom))))
```

## Layout and identity

Use `row key gap alignment children ...`, `column key gap alignment children ...`, `stack key horizontal vertical children ...` or `inset key padding child`. Children follow the [layout constraints](layout.md). The root fills the supplied area. Inset centers its child. Use `(ui:size width height element)` to change any child's constraints. A spacer fills spare space.

Every element has a key unique among its siblings. Keep keys stable when sorting, such as a contact ID instead of the row index. Reconciliation matches parent, key and element kind. A surviving node keeps its ID. Replacing the kind, reparenting or removing and reinserting a node creates a fresh ID. Reusing the same description with unchanged bounds and enabled state also reuses its arranged subtree.

## Headless inspection

Use `(ui:make-tree)` for a new independent tree and `(ui:reconcile! tree (view model) bounds)` to update it. `(ui:nodes tree)` lists nodes in paint order. `(ui:semantics tree)` lists labels and controls in reading order. Inspect them with `node-id`, `node-key`, `node-role`, `node-name`, `node-value`, `node-bounds`, `node-enabled?` and `node-selected?`. Disabled containers disable their descendants. The tree owns interaction state. The application owns the values displayed by fields and checkboxes.
