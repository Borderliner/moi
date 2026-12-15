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

## Keyed elements

Use `(prefix (moi container tree) container/)` for a headless tree. Layout calculates the destination. The current `node-bounds` is the box used by painters, accessible nodes, keyboard placement and pointer input.

```scheme
(define (chip x dragging?)
  (container/transition (and (not dragging?) (m:spring))
    (container/offset x 0 (container/size 96 48 (container/button 'chip "Slide" '(slide))))))
```

- `transition` applies a curve to changes in position and size. Descendants inherit the curve unless they specify their own. Use `#f` while dragging and restore a spring on release. `offset` shifts an element and its contents after space has been allocated, leaving siblings in place. Size is clamped at zero during overshoot.
- `(container/animate 'angle degrees curve element)` adds a scalar for a custom painter to read with `(container/animated node 'angle)`. Names are unique symbols per element. A painted transform only changes pixels. Use a layout transition to move a control's hit area.
- On first appearance an element starts at its destination. Keep the parent, key and kind stable to animate later changes. Removing the element drops its animation. Replacement and reparenting create fresh nodes.
- In headless tests call `(container/advance! tree elapsed-seconds)` between reconciliations. It returns the new `(container/animating? tree)` state. Draw the final sample even when this returns `#f`. `(container/set-reduced-motion! tree #t)` finishes active tracks and snaps future changes until disabled. Read the setting with `(container/reduced-motion? tree)`.

## Running on Windows and Android

`(moi container)` re-exports the tree API. `container/run` advances the existing tree with foreground elapsed time before reconciling changed targets. A long idle interval cannot consume a new animation. Motion frames reuse the view description, publish changed accessibility bounds and request another frame only while tracks remain active. Presentation uses [SDL renderer VSync](https://wiki.libsdl.org/SDL3/SDL_GetRenderVSync) when enabled, with a 60 Hz timer fallback. Resuming starts with a zero time step.

The UI checks [Windows client-area animation](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-systemparametersinfow) and [Android animator enablement](https://developer.android.com/reference/android/animation/ValueAnimator#areAnimatorsEnabled()) on redraw. When disabled, the next frame shows the destination. Positive Android duration scales all use the app's timing. Call `(container/reduce-motion? #t)` to request reduced motion within your app. `#f` restores the system preference. A painter can consult `(container/reduced-motion? tree)` for custom effects. Standalone tracks in `(moi motion)` are pure and have no access to OS preferences.

## Try the demo

Run `./moi.ps1 run examples/hello.moi -Target windows`. Tap the mascot to make it hop, drag it sideways or up, then release to let it spring back. Switch tabs before the indicator arrives to reverse the transition. The [view](../examples/hello.moi) gives the indicator a stable key and animates the mascot's two painter values. The [model](../examples/demo/model.moi) stores the drag displacement and destination. It never schedules a per-frame timer.

## Screen entry and shared elements

`(container/enter-from dx dy curve element)` animates a newly mounted subtree from a relative offset. Children inherit the offset and transition. A surviving key continues from its current bounds. Use a fresh screen identity for each visit.

Wrap matching controls on the source and destination screens in `(container/shared key element)`. A unique visible source with this key supplies the starting position and size, including scroll offsets. The destination keeps its own identity, actions, focus and appearance. Pick the same logical item on both screens. A missing or ambiguous source falls back to the normal entry transition.

```scheme
(container/enter-from 320 0 'move
  (container/stack 'details 'center 'start
    (container/shared 'cover (container/size 200 200 cover))))
```

Input and accessibility follow the animated bounds. Reduced motion skips the transition.

## Sliding a panel

A panel needs a destination, an offscreen position and a way to stop receiving input when dismissed. Before, a custom panel combined three modifiers and had to distinguish first entry from a hidden first mount.

```scheme
(let ([open? (panel-open? model)])
  (if open?
      (container/enter-from 0 (- bottom y) rise (container/offset x y panel))
      (container/inert #t (container/transition fall (container/offset x bottom panel)))))
```

After, `container/slide` groups each position with its arrival curve.

```scheme
(container/slide (panel-open? model)
  [x y (m:spring 3.5 .89)]
  [x bottom (m:tween .19 'ease-in)]
  panel)
```

Coordinates are offsets from the child’s normal layout position. The macro evaluates the condition, both coordinate pairs, the selected curve and the child once in that order. Use finite coordinates and the same curves or theme tokens as `container/transition`. Keep the child mounted with a stable key during dismissal so a reversal starts at the current position. A visible first mount enters from the hidden point. A hidden first mount starts there immediately. Dismissal immediately excludes the subtree from pointer input, keyboard focus and accessibility. Reduced motion snaps to the destination.

The slide animates its origin as a unit. Its contents use local coordinates, so a row mounted halfway through the slide appears inside the moving panel. A resize or tab change lays out the new contents immediately. Put an explicit `transition` on a child for a separate animation within the panel. A settled hidden slide stays hidden on resize.

For a dialog that should unmount after dismissal, keep a keyed
`container/presence` slot in the parent stack and change its visibility.
Place a sized child relative to the slot's top left.

```scheme
(container/presence 'library open?
  (container/slide-in 'right (motion/spring 3.2 .88))
  (container/slide-out 'right (motion/tween .18 'ease-in))
  (container/at x y width height (library-view model)))
```

The child expression runs only while open. Closing releases keyboard focus,
pointer capture and accessibility immediately. The last mounted content
slides to the chosen edge (`left`, `right`, `top` or `bottom`) and no longer
blocks taps. Reopen during the exit to reverse from the current position.
Once the track settles, or immediately under reduced motion, the slot
releases its child. Put the scrim alongside the slot and drive its opacity
from a root animation. Use `container/slide` for panels that should stay mounted.

Use [a modal control](controls.md) when you need a scrim and Back handling. A custom slide moves only its own child. Choose an offscreen position and mark background content inert yourself for a custom modal.

## Continuous motion in a custom painter

Inside a `container/paint` callback, `(container/animation-time key)` requests another frame and returns elapsed seconds. The first call returns zero. The same key shares a clock across callbacks in that view. Time excludes app suspension. With reduced motion enabled the call returns `#f` and requests no frames.

Use a stable key such as `(list 'title track-id)`. Call it only while the animation is visible and needed. For example, measure a title first and request time only if it overflows its available width. A frame without a request drops that key, so showing the title again starts at the beginning. This keeps redraws independent of model changes and playback speed.

### Scrolling a title

Call `container/marquee` inside a painter. Supply a stable identity and the amount by which the text exceeds the available width. The result is a nonnegative offset to subtract from the text position, or `#f` if the text fits or motion is reduced. Zero is a valid offset in Scheme. Clip the text to its available region and choose how to render the static fallback.

```scheme
(let* ([overflow (- text-width available)]
       [dx (container/marquee (list 'title id name) overflow)])
  (if dx
      (draw-clipped-title (- x dx) name)
      (draw-fitted-title x name)))
```

The title holds at each end for 1.45 seconds and travels at up to 43 logical units per second. `(container/marquee key overflow speed hold)` sets a positive speed and nonnegative pause in seconds. A new key, distance or timing restarts the motion. Fitting or reduced titles request no frames. Use `(m:marquee-offset overflow seconds)` or `(m:marquee-offset overflow seconds speed hold)` from `(moi motion)` to sample the same trajectory without a UI clock. Nonpositive distances sample as zero.

[Sona’s title painter](../examples/sona/sona/transport.moi) handles the font, clipping, edge fades and ellipsis locally.
