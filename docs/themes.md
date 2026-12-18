# The moi design system

In `.moi`, import `moi/theme`. In Scheme, import `(prefix (moi theme) theme/)`. Each theme is an immutable Scheme value. Keep the chosen theme in your model and reuse it between frames. The library works without SDL.

| Theme | Background | Surface | Text | Accent | Text on background | Text on accent |
| --- | --- | --- | --- | --- | ---: | ---: |
| `theme/night` | #111B25 | #1E2E3C | #EFF8F6 | #9BF1C9 | 16.09 | 13.10 |
| `theme/day` | #F2F7F5 | #FFFFFF | #102F30 | #00634E | 13.18 | 7.25 |
| `theme/high-contrast` | #000000 | #101010 | #FFFFFF | #87FFE3 | 21.00 | 17.44 |

## Deriving a theme

Save this [host test](testing.md#testing-an-app) in `tests/garden.moi` to check the palette without opening a window. The application only needs the theme and motion imports.

```scheme
(import
  (open moi/test)
  moi/theme
  moi/motion)
(def garden
  (theme/derive theme/day
    '(color accent #x4056a1)
    '(type title 28)
    '(space lg 18)
    '(radius control 8)
    (list 'motion 'move (motion/tween .18))))

(test "Garden text contrast"
  (expect (theme/contrast-issues garden) => '()))
```

Each override is a list of group, name and value. Later changes take precedence. Unknown names, invalid values and unsafe font paths raise an error. Read tokens with `(theme/color garden 'accent)`, `(theme/type-size garden 'title)`, `(theme/space garden 'lg)`, `(theme/radius garden 'control)`, `(theme/motion garden 'move)` or `(theme/font garden)`.

| Group | Tokens and defaults |
| --- | --- |
| `color` | Packed RGB. Use `background`, `surface`, `control`, `hover`, `pressed`, `text`, `muted`, `accent`, `accent-hover`, `accent-pressed`, `on-accent`, `focus`, `outline`, `info` and `danger`. |
| `type` | Logical sizes for `caption` 14, `control` 17, `body` 18, `title` 26 and `display` 34. |
| `font` | `family` defaults to #f for the platform face and its system glyph fallback. Supply a [packaged font](canvas.md) such as `"fonts/ui.ttf"` to share a typeface between platforms. |
| `space` | `xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 20. Default heights are `control` 52 and `field` 56, both at least 44. `ring` 3 reserves focus space. |
| `radius` | `mark` 6, `control` 13, `panel` 20, `pill` 32. Zero gives square corners. |
| `motion` | `quick` 140 ms, `move` 240 ms, `bounce` 3.4 Hz spring with damping ratio 0.52. Use any [motion curve](motion.md) or #f to snap. |
| `surface` | `opacity` requests a tint between 0 and 1. Night and Day use 0.90. High Contrast is opaque. |

## Checking contrast

`(theme/contrast-ratio a b)` takes two packed RGB colors. `(theme/contrast-issues theme)` returns a list of failing foreground/background token pairs. The automatic checks use [relative luminance](https://www.w3.org/TR/WCAG22/#dfn-relative-luminance) and target [4.5 to 1 for text](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) and [3 to 1 for outlines and focus](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html). Check custom painters, gradients, disabled states and text over images separately. Deriving a theme never silently changes your colors.

## Theme inheritance

Import `(prefix (moi view tree) view/)` for headless tests. The default theme is Night. Apply `(view/themed garden element)` at the root or on any subtree. A nested theme replaces the inherited theme for that branch. Use `theme/derive` when you only need a few local changes. The modifier adds no node. A new theme recalculates inherited sizes and movement while preserving the identities, focus, editing state and capture of surviving controls.

- Supply a spacing token such as `'md` in place of a numeric row or column gap or inset padding. The container resolves it against its theme.
- `(view/type-style 'title element)` sets the element's type role. Labels default to body. Controls default to control. Their default heights grow with type size. Explicit `view/size` constraints take priority, including #f for flexible space.
- Pass `'move`, `'quick` or `'bounce` in place of a curve in `view/transition` or `view/animate`. Each node resolves inherited motion names in its own theme. System reduced motion still takes priority.
- `(view/surface key finish padding child)` centers its child inside a padded container. Choose `'solid` or `'glass`. Inspect the resolved theme, type role and surface treatment with `view/node-theme`, `view/node-type` and `view/node-finish`.

## Default painters and transparency

`(moi view)` re-exports the theme modifiers. The root theme supplies the window background. Buttons, fields, checkboxes, labels, focus rings and the text cursor use the resolved theme. Captions use the muted color. A field uses the same face and size for drawing, scrolling, measuring the caret and reporting the keyboard area. In custom painters, read `(view/node-theme node)` to use the same palette.

Solid surfaces use the surface color and panel radius. A glass surface adds a translucent tint and a fine rim. The responsive SDL GPU renderer can also [blur the backdrop](canvas.md#backdrop-blur-glass-and-shadows). Visible glass panels share one capture of the scene behind the first panel. Other accelerated renderers keep the tint and rim. Call `(view/transparency? #f)` to force opaque surfaces. Software rendering and the High Contrast preset also use opaque surfaces.

`(theme/glass-opacity theme accelerated? allowed?)` returns the requested opacity only if text, muted, accent and focus clear the contrast thresholds over the full estimated sRGB backdrop range. Otherwise it returns 1. This safeguard assumes standard alpha compositing. Keep content inside the rim with padding. Supply a suitable opaque color if you change the theme, and check custom text separately.

## Try the mascot demo

<p align="center">
  <img src="greeting.png" width="220" alt="Night theme with the pixel robot, greeting and tap counter">
  <img src="day.png" width="220" alt="Day theme with the theme switch focused">
  <img src="high-contrast.png" width="220" alt="High Contrast theme with a bright yellow focus outline">
</p>

Download the [Windows and Android demos](https://github.com/moi-meta/moi/releases/latest) or run `.\moi.cmd run --target windows` from the repository root. Tap the robot twice, open **Motion** and return to **Hello**. The tap count should still be two.

Use the button above the robot to cycle through Night, Day and High Contrast. The active tab, counter and sensor data stay in the model. The switch is local to this run. The [view](../examples/hello.moi) uses the resolved palette for its painters, a glass navigation surface, and named motion curves for the highlight and robot.

The mascot is available as an [SVG](../assets/moi.svg), a [PNG](../assets/moi.png) and a [Windows icon](../assets/moi.ico).

## Theme studio

Run `.\moi.cmd run examples/themes.moi --target windows` or build the same [example](../examples/themes.moi) for Android. Type a name, choose a palette, then toggle Square corners and Larger type. The preview derives its appearance from those settings. Changing the palette leaves the text and other options intact. Reset preview restores the initial configuration.

This view uses Day for the page and Night for the button.

```scheme
(import
  moi/view
  moi/theme)
(defn view [count]
  (view/themed theme/day
    (view/inset 'page 'xl
      (view/column 'main 'md 'center
        (view/type-style 'title (view/label 'value (format "Count  ~a" count)))
        (view/themed theme/night (view/button 'add "Add one" '(add)))))))
(view/run 0 (fn [n event] (if (eq? (car event) 'add) (+ n 1) n)) view)
```
