# Motion

Import `(prefix (moi motion) m:)` to sample a scalar in pure Scheme. A track is immutable. Keep the result of each operation.

```scheme
(define rise (m:retarget (m:at 0) 48 (m:spring 3 .75)))
(define halfway (m:advance rise .10))
(define fall (m:retarget halfway 0 (m:spring 3 .75)))
(m:value (m:advance fall .05))
```

- `at` creates a stationary track. Read `value`, `target`, `velocity` (units per second) and `moving?`. `finish` returns the exact target at rest.
- `advance` takes elapsed seconds, including any skipped frames. Pass zero to freeze. The implementation evaluates the trajectory from its initial conditions, so frame rate does not set the speed.
- `retarget` starts at the current position. Springs carry the previous velocity through a reversal. Supply an optional fourth argument for an explicit release velocity. Repeating the same destination and curve without a velocity preserves progress. Use `#f` for direct manipulation.
- `(m:spring)` defaults to 3 Hz and a damping ratio of 0.75. `(m:spring hz ratio)` accepts 0.001–1000 Hz and ratios from 0.001 to 100. Ratios below one allow overshoot. One is critically damped. Higher values settle more slowly. Springs snap to rest within 0.0001 units and 0.001 units per second of rest.
- `(m:tween seconds)` uses cubic smoothstep. An optional second argument selects `'linear`, `'ease-in`, `'ease-out` or `'ease-in-out`. A tween starts its own easing when interrupted. Zero duration snaps. `curve?` recognizes both kinds of curve.

Use finite real values and nonnegative time intervals. Clamp samples for properties with hard limits such as opacity. A spring may cross its target several times before settling.
