# Motion

In `.moi`, import `moi/motion`. In Scheme, import `(prefix (moi motion) motion/)` to sample a scalar in pure Scheme. A track is immutable. Keep the result of each operation.

```scheme
(def rise (motion/retarget (motion/at 0) 48 (motion/spring 3 .75)))
(def halfway (motion/advance rise .10))
(def fall (motion/retarget halfway 0 (motion/spring 3 .75)))
(motion/value (motion/advance fall .05))
```

- `at` creates a stationary track. Read `value`, `target`, `velocity` (units per second) and `moving?`. `finish` returns the exact target at rest.
- `advance` takes elapsed seconds, including any skipped frames. Pass zero to freeze. The implementation evaluates the trajectory from its initial conditions, so frame rate does not set the speed.
- `retarget` starts at the current position. Springs carry the previous velocity through a reversal. Supply an optional fourth argument for an explicit release velocity. Repeating the same destination and curve without a velocity preserves progress. Use `#f` for direct manipulation.
- `(motion/spring)` defaults to 3 Hz and a damping ratio of 0.75. `(motion/spring hz ratio)` accepts 0.001–1000 Hz and ratios from 0.001 to 100. Ratios below one allow overshoot. One is critically damped. Higher values settle more slowly. Springs snap to rest within 0.0001 units and 0.001 units per second of rest.
- `(motion/tween seconds)` uses cubic smoothstep. An optional second argument selects `'linear`, `'ease-in`, `'ease-out` or `'ease-in-out`. A tween starts its own easing when interrupted. Zero duration snaps. `curve?` recognizes both kinds of curve.

Use finite real values and nonnegative time intervals. Clamp samples for properties with hard limits such as opacity. A spring may cross its target several times before settling.

## Tune a running animation

Start a project with `moi dev`. Open a second terminal and run `moi repl --target windows`, replacing `windows` with the running target. Trigger a transition in the app. Try this with the calendar in [Daybreak](../examples/daybreak/day/sheets.moi).

```text
,motion
,motion select panel y
,motion scrub 0.06
,motion spring 4 0.72
,motion step 1/60
,motion show
,motion replay
,motion copy
```

`,motion` lists the last transition on each mounted axis or named channel. Each row gives the node ID, component when available, key, slot, current value, target, velocity in units per second, curve and playback state. A `>` marks the selection. Short animations stay available for replay after settling. An element that has never moved has no trajectory to inspect.

Use `,motion select [COMPONENT] KEY SLOT`. For example, `,motion select sheets panel y` scopes the lookup to a component. For repeated keys, automatic keys or names with spaces, use the displayed node ID, as in `,motion select #17 y`. Geometry slots are `x`, `y`, `width` and `height` in local layout coordinates. Use `channel:amount` for a `view/animate` channel named `amount`. The short form `amount` also works when unambiguous. Free-running painter code, scroll inertia and standalone tracks held in your model are outside this inspector.

| REPL command | Effect on the selection |
| --- | --- |
| `,motion pause` or `,motion resume` | Hold the displayed sample or continue it on the view clock. |
| `,motion step 1/60` | Advance by a relative interval and pause. A settled sample stays at rest. |
| `,motion scrub 0.10` | Sample 100 ms from the transition’s start with the current curve and pause. Step and scrub accept 0 through 86,400 seconds. |
| `,motion spring 4 0.72` | Change frequency and damping, carrying the current position and velocity. |
| `,motion tween 0.22 ease-out` | Change duration and easing. Tweens start their own easing at the current position. Use zero to snap or at least one microsecond. |
| `,motion target 780` | Start a new segment at the displayed value. For a reversal, use the original starting coordinate. A paused track remains paused. |
| `,motion replay` | Play the current curve from the segment’s original position and velocity. Use this after tuning a settled track. |
| `,motion copy` | Print a source expression such as `(motion/spring 4.0 0.72)`. Paste it into the transition in a file importing `moi/motion`. The command leaves the file and clipboard alone. |
| `,motion reset` | Drop the selection and show the app’s current animation. |

Only one scalar is overridden at a time. The app keeps processing events, and its own animation progresses underneath. The preview affects drawing, child positions, input bounds and accessibility bounds. If the app changes the target while you tune, the preview follows from its current sample. Selecting another track, removing the node or channel, switching history snapshots, reloading code or resetting the inspector discards the override. An outgoing panel can still unmount when its declared exit completes. Reduced motion clears the preview and prevents replay.

## Keyed elements

Use `moi/view/tree:view` for a headless tree. Layout calculates the destination. The current `node-bounds` is the box used by painters, accessible nodes, keyboard placement and pointer input.

```scheme
(defn chip [x dragging?]
  (view/transition (and (not dragging?) (motion/spring))
    (view/offset x 0 (view/size 96 48 (view/button 'chip "Slide" '(slide))))))
```

- `transition` applies a curve to changes in position and size. Descendants inherit the curve unless they specify their own. Use `#f` while dragging and restore a spring on release. `offset` shifts an element and its contents after space has been allocated, leaving siblings in place. Size is clamped at zero during overshoot.
- `(view/animate 'angle degrees curve element)` adds a scalar for a custom painter to read with `(view/animated node 'angle)`. Names are unique symbols per element. A painted transform only changes pixels. Use a layout transition to move a control's hit area.
- On first appearance an element starts at its destination. Keep the parent, key and kind stable to animate later changes. Removing the element drops its animation. Replacement and reparenting create fresh nodes.
- In headless tests call `(view/advance! tree elapsed-seconds)` between reconciliations. It returns the new `(view/animating? tree)` state. Draw the final sample even when this returns `#f`. `(view/set-reduced-motion! tree #t)` finishes active tracks and snaps future changes until disabled. Read the setting with `(view/reduced-motion? tree)`.

## Running on Windows and Android

`(moi view)` re-exports the tree API. `view/run` advances the existing tree with foreground elapsed time before reconciling changed targets. A long idle interval cannot consume a new animation. Motion frames reuse the view description, publish changed accessibility bounds and request another frame only while tracks remain active. Presentation uses [SDL renderer VSync](https://wiki.libsdl.org/SDL3/SDL_GetRenderVSync) when enabled, with a 60 Hz timer fallback. Resuming starts with a zero time step.

The UI checks [Windows client-area animation](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-systemparametersinfow) and [Android animator enablement](https://developer.android.com/reference/android/animation/ValueAnimator#areAnimatorsEnabled()) on redraw. When disabled, the next frame shows the destination. Positive Android duration scales all use the app's timing. Call `(view/reduce-motion? #t)` to request reduced motion within your app. `#f` restores the system preference. A painter can consult `(view/reduced-motion? tree)` for custom effects. Standalone tracks in `(moi motion)` are pure and have no access to OS preferences.

## Try the demo

The Motion tab in [Hello](../examples/hello.moi) shows accelerometer data. The animation examples are the mascot and the tab indicator.

[View the original Android sensor screen](motion.png)

Run `.\moi.cmd run examples/hello.moi --target windows`. Tap the mascot to make it hop, drag it sideways or up, then release to let it spring back. Switch tabs before the indicator arrives to reverse the transition. The [view](../examples/hello.moi) gives the indicator a stable key and animates the mascot's two painter values. The [model](../examples/demo/model.moi) stores the drag displacement and destination. It never schedules a per-frame timer.

## Screen entry and shared elements

`(view/enter-from dx dy curve element)` animates a newly mounted subtree from a relative offset. Children inherit the offset and transition. A surviving key continues from its current bounds. Use a fresh screen identity for each visit.

Wrap matching controls on the source and destination screens in `(view/shared key element)`. A unique visible source with this key supplies the starting position and size, including scroll offsets. The destination keeps its own identity, actions, focus and appearance. Pick the same logical item on both screens. A missing or ambiguous source falls back to the normal entry transition.

```scheme
(view/enter-from 320 0 'move
  (view/stack 'details 'center 'start
    (view/shared 'cover (view/size 200 200 cover))))
```

Input and accessibility follow the animated bounds. Reduced motion skips the transition.

## Sliding a panel

A panel needs a destination, an offscreen position and a way to stop receiving input when dismissed. Before, a custom panel combined three modifiers and had to distinguish first entry from a hidden first mount.

```scheme
(let ([open? (panel-open? model)])
  (if open?
      (view/enter-from 0 (- bottom y) rise (view/offset x y panel))
      (view/inert #t (view/transition fall (view/offset x bottom panel)))))
```

After, `view/slide` groups each position with its arrival curve.

```scheme
(view/slide (panel-open? model)
  [x y (motion/spring 3.5 .89)]
  [x bottom (motion/tween .19 'ease-in)]
  panel)
```

Coordinates are offsets from the child’s normal layout position. The macro evaluates the condition, both coordinate pairs, the selected curve and the child once in that order. Use finite coordinates and the same curves or theme tokens as `view/transition`. Keep the child mounted with a stable key during dismissal so a reversal starts at the current position. A visible first mount enters from the hidden point. A hidden first mount starts there immediately. Dismissal immediately excludes the subtree from pointer input, keyboard focus and accessibility. Reduced motion snaps to the destination.

Wrap the enclosing stack in `(view/clip-children stack)` to keep child drawing and pointer hits inside the stack’s current bounds. This leaves layout and scrolling unchanged.

The slide animates its origin as a unit. Its contents use local coordinates, so a row mounted halfway through the slide appears inside the moving panel. A resize or tab change lays out the new contents immediately. Put an explicit `transition` on a child for a separate animation within the panel. A settled hidden slide stays hidden on resize.

For a dialog that should unmount after dismissal, keep a keyed
`view/presence` slot in the parent stack and change its visibility.
Place a sized child relative to the slot's top left.

```scheme
(view/presence 'library open?
  (view/slide-in 'right (motion/spring 3.2 .88))
  (view/slide-out 'right (motion/tween .18 'ease-in))
  (view/at x y width height (library-view model)))
```

The child expression runs only while open. Closing releases keyboard focus,
pointer capture and accessibility immediately. The last mounted content
slides to the chosen edge (`left`, `right`, `top` or `bottom`) and no longer
blocks taps. Reopen during the exit to reverse from the current position.
Once the track settles, or immediately under reduced motion, the slot
releases its child. Put the scrim alongside the slot and drive its opacity
from a root animation. Use `view/slide` for panels that should stay mounted.

Use [a modal control](controls.md) when you need a scrim and Back handling. A custom slide moves only its own child. Choose an offscreen position and mark background content inert yourself for a custom modal.

## Continuous motion in a custom painter

Inside a `view/paint` callback, `(view/animation-time key)` requests another frame and returns elapsed seconds. The first call returns zero. The same key shares a clock across callbacks in that view. Time excludes app suspension. With reduced motion enabled the call returns `#f` and requests no frames.

Use a stable key such as `(list 'title track-id)`. Call it only while the animation is visible and needed. For example, measure a title first and request time only if it overflows its available width. A frame without a request drops that key, so showing the title again starts at the beginning. This keeps redraws independent of model changes and playback speed.

### Scrolling a title

Call `view/marquee` inside a painter. Supply a stable identity and the amount by which the text exceeds the available width. The result is a nonnegative offset to subtract from the text position, or `#f` if the text fits or motion is reduced. Zero is a valid offset in Scheme. Clip the text to its available region and choose how to render the static fallback.

```scheme
(let* ([overflow (- text-width available)]
       [dx (view/marquee (list 'title id name) overflow)])
  (if dx
      (draw-clipped-title (- x dx) name)
      (draw-fitted-title x name)))
```

The title holds at each end for 1.45 seconds and travels at up to 43 logical units per second. `(view/marquee key overflow speed hold)` sets a positive speed and nonnegative pause in seconds. A new key, distance or timing restarts the motion. Fitting or reduced titles request no frames. Use `(motion/marquee-offset overflow seconds)` or `(motion/marquee-offset overflow seconds speed hold)` from `(moi motion)` to sample the same trajectory without a UI clock. Nonpositive distances sample as zero.

[Sona’s title painter](../examples/sona/sona/transport.moi) handles the font, clipping, edge fades and ellipsis locally.
