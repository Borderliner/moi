# Canvas and display

Import `(prefix (moi canvas) c:)` and `(prefix (moi layout) l:)`. Call `(c:responsive!)` once before `moi:run` to draw in density-independent units across the whole window. The default keeps the 360 × 640 letterboxed canvas. Windows apps that opt in can resize their window.

Use `(c:viewport)` for backgrounds and `(c:safe-area)` for interactive content. Both return layout rectangles. Query them again when drawing or hit testing. Resize, scale, safe-area and renderer changes request a fresh frame. Tap events use the current logical coordinates. `(c:display-scale)` gives the pixel scale in responsive mode and 1 on the compatibility canvas.

SDL selects its rendering backend at startup. `(c:backend)` returns its name. `(c:accelerated?)` distinguishes SDL's accelerated backends from its software renderer. A driver or emulator may implement a graphics API in software. `(c:texture-limit)` returns the reported maximum texture dimension, or zero when unknown.
