# The moi design system

Import `(prefix (moi theme) t:)`. Each theme is an immutable Scheme value. Keep the chosen theme in your model and reuse it between frames. The library works without SDL.

| Theme | Background | Surface | Text | Accent | Text on background | Text on accent |
| --- | --- | --- | --- | --- | ---: | ---: |
| `t:night` | #111B25 | #1E2E3C | #EFF8F6 | #9BF1C9 | 16.09 | 13.10 |
| `t:day` | #F2F7F5 | #FFFFFF | #102F30 | #00634E | 13.18 | 7.25 |
| `t:high-contrast` | #000000 | #101010 | #FFFFFF | #87FFE3 | 21.00 | 17.44 |

## Deriving a theme

```scheme
(import (chezscheme) (prefix (moi theme) t:) (prefix (moi motion) m:))
(define garden
  (t:derive t:day
    '(color accent #x4056a1)
    '(type title 28)
    '(space lg 18)
    '(radius control 8)
    (list 'motion 'move (m:tween .18))))
(assert (null? (t:contrast-issues garden)))
```

Each override is a list of group, name and value. Later changes take precedence. Unknown names, invalid values and unsafe font paths raise an error. Read tokens with `(t:color garden 'accent)`, `(t:type-size garden 'title)`, `(t:space garden 'lg)`, `(t:radius garden 'control)`, `(t:motion garden 'move)` or `(t:font garden)`.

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

`(t:contrast-ratio a b)` takes two packed RGB colors. `(t:contrast-issues theme)` returns a list of failing foreground/background token pairs. The automatic checks use [relative luminance](https://www.w3.org/TR/WCAG22/#dfn-relative-luminance) and target [4.5 to 1 for text](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html) and [3 to 1 for outlines and focus](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html). Check custom painters, gradients, disabled states and text over images separately. Deriving a theme never silently changes your colors.
