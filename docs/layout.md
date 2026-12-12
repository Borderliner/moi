# Responsive layout

Import `(prefix (moi layout) l:)`. Layout is pure Scheme and works in headless tests.

```scheme
(define (toolbar area)
  (l:row (l:inset area 12) 8 'center
    (l:item 'back 44 44)
    (l:item 'title (l:flex 1 32 #f) 24)
    (l:item 'menu 44 44)))
```

- `(l:bounds x y width height)` constructs a rectangle. Access it with `l:bounds?`, `l:x`, `l:y`, `l:width` and `l:height`. `l:contains?` includes the top and left edges, excluding the bottom and right edges. `l:inset` takes one padding or left, top, right and bottom.
- `(l:item key width height)` accepts a stable symbol, string or exact integer. Keys must be unique among siblings. A dimension can be a fixed length, `#f` for flexible space, `(l:flex weight)` or `(l:flex weight minimum maximum)` with an optional upper limit expressed as `#f`.
- `l:row` and `l:column` take a rectangle, gap, cross-axis alignment and zero or more items. Alignment is `'start`, `'center` or `'end`. After gaps and minimums, children share spare room by weight up to their limits. If space runs out, minimums shrink proportionally. Cross-axis lengths fill up to their maximum.
- `(l:stack area horizontal vertical item ...)` overlays children. Later items sit on top.
- `(l:bounds-of layout key)` returns a rectangle to draw in or pass to another layout. `(l:hit-test layout x y)` returns the topmost key. Both return `#f` for a miss.
- `(l:interpolate previous next progress)` blends matching rectangles by key at progress 0 through 1. New items start in their destination and removed keys disappear immediately. Use the resulting layout for both painting and hit testing. The application supplies progress, so a timer or a gesture can drive the same transition.
