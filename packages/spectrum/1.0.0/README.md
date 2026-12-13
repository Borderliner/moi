# Spectrum

Convert an integer hue in degrees and integer saturation and value percentages into packed RGB. The hue wraps at 360°. No external binary downloads or permissions are needed.

```scheme
(import (spectrum))
(hsv->rgb 180 100 100)  ; #x00ffff
```

The native plugin uses moi ABI 1 on Windows x64, Android arm64-v8a and Android x86_64. Call it in a running application. See [Palette](../../../examples/palette).
