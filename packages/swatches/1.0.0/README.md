# Swatches

Build color pickers using moi buttons with hex accessibility labels, keyboard focus, a selected state and custom painting. Requires Spectrum 1.0.0. Import the library after adding the two packages.

```scheme
(import (swatches))
(define shades (ramp 168))
(hex-color (car shades))
(swatch-button 'mint (car shades) #t '(pick 0))
```

The ramp returns five packed RGB colors. Each button measures 48 by 64 logical units. Use a unique key and supply the event for your reducer. See [Palette](../../../examples/palette).
