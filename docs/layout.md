# Responsive layout

In `.moi`, import `moi/layout`. In Scheme, import `(prefix (moi layout) layout/)`. Layout is pure Scheme and works in headless tests.

```scheme
(defn toolbar [area]
  (layout/row (layout/inset area 12) 8 'center
    (layout/item 'back 44 44)
    (layout/item 'title (layout/flex 1 32 #f) 24)
    (layout/item 'menu 44 44)))
```

- `(layout/bounds x y width height)` constructs a rectangle. Access it with `layout/bounds?`, `layout/x`, `layout/y`, `layout/width` and `layout/height`. `layout/contains?` includes the top and left edges, excluding the bottom and right edges. `layout/inset` takes one padding or left, top, right and bottom.
- `(layout/item key width height)` accepts a stable symbol, string or exact integer. Keys must be unique among siblings. A dimension can be a fixed length, `#f` for flexible space, `(layout/flex weight)` or `(layout/flex weight minimum maximum)` with an optional upper limit expressed as `#f`.
- `layout/row` and `layout/column` take a rectangle, gap, cross-axis alignment and zero or more items. Alignment is `'start`, `'center` or `'end`. After gaps and minimums, children share spare room by weight up to their limits. If space runs out, minimums shrink proportionally. Cross-axis lengths fill up to their maximum.
- `(layout/stack area horizontal vertical item ...)` overlays children. Later items sit on top.
- `(layout/grid area columns gap direction item ...)` keeps one list of siblings as the column count changes. Oversized gaps shrink independently on each axis. A cell can reach zero width or height.
- `(layout/bounds-of layout key)` returns a rectangle to draw in or pass to another layout. `(layout/hit-test layout x y)` returns the topmost key. Both return `#f` for a miss. Large layouts index keys for repeated lookups, including during interpolation. Hit testing still follows paint order.
- `(layout/interpolate previous next progress)` blends matching rectangles by key at progress 0 through 1. New items start in their destination and removed keys disappear immediately. Use the resulting layout for both painting and hit testing. The application supplies progress, so a timer or a gesture can drive the same transition.
