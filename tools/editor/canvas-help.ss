;; Canvas operations have side effects or return renderer-specific results.
;; Use the public drawing contract rather than the native FFI parameters.
(document! "canvas"
 '((responsive! "Call once before starting the drawing loop to use the whole window in density-independent units."
    "No useful value. Enables responsive drawing." "(@)")
   (window-size! "Request an initial desktop window size in logical units in the start handler."
    "A success flag, `#f` on Android or when resizing is unavailable." "(@ 1024 740)")
   (viewport "Read the entire drawing area including space behind system bars." "A layout rectangle." "(@)")
   (safe-area "Find the space available for controls after system insets." "A layout rectangle." "(@)")
   (insets "Read system-bars, cutout, gestures or keyboard edges in logical units. Use the maximum of overlapping edges. The view tracks changes. On hosts without separate insets, use safe-area."
    "A record with left, top, right, bottom and supported? fields." "(let ([ime (@ :keyboard)]) ime.bottom)")
   (display-scale "Read the ratio of physical pixels to logical units." "The current scale, or 1 on the compatibility canvas." "(@)")
   (backend (()) "Identify the active SDL renderer." "A backend name string." "(@)")
   (accelerated? "Check whether SDL selected a renderer other than its software backend." "A boolean." "(@)")
   (texture-limit (()) "Read the renderer's maximum texture dimension." "A pixel count, or zero when unknown." "(@)")
   (region (("key" "bounds" "body ..."))
    "Mark part of a painter so the live inspector can jump to its source. Give `key` a unique name within the node using a symbol, string or exact integer. Pass a `layout/bounds` rectangle in the current canvas coordinates. Standalone builds skip the key and bounds, so keep both free of side effects."
    "The values of the last drawing expression. The region adds no input handlers."
    "(let ([box (layout/bounds 8 8 64 24)])\n  (@ 'badge box\n    (%rounded-rect box 12 #x92f4cd)))")
   (with (("([scope args ...] ...)" "body ..."))
    "Apply drawing scopes in order and restore them afterward. Use unprefixed `translate`, `scale`, `rotate`, `opacity`, `clip` or `composite` inside the scope list."
    "The result of the body." "(@ ([translate 12 20] [opacity 0.8])\n  (%rectangle box #x92f4cd))")
   (translate "Shift the drawing origin by x and y while running a zero-argument function."
    "The function's result." "(@ 20 8 (fn [] (draw-icon)))")
   (scale "Multiply horizontal and vertical coordinates while running a zero-argument function."
    "The function's result." "(@ 2 2 (fn [] (draw-icon)))")
   (rotate "Rotate about the current origin by an angle in radians while running a zero-argument function."
    "The function's result." "(@ 0.25 (fn [] (draw-icon)))")
   (opacity "Multiply the current alpha by a number from 0 to 1 for the duration of a zero-argument function."
    "The function's result." "(@ 0.6 (fn [] (draw-icon)))")
   (clip "Intersect the current clipping region with a layout rectangle for the duration of a zero-argument function."
    "The function's result." "(@ area (fn [] (draw-list)))")
   (composite "Set the blend mode for a zero-argument drawing function. Use `:over`, `:add`, `:multiply` or `:copy`."
    "The function's result." "(@ :add (fn [] (draw-glow)))")
   (backdrop "Clear the frame with an RGB color and call a drawing function once. Draw glass or blur after the capture. Captures cannot nest."
    "`:gpu` or `:fallback`." "(@ #x141326 (fn [] (draw-background)))")
   (backdrop-layer "Cache one transparent layer over a keyed backdrop. Include every changing input in the key. Use 'prepare before the callback to warm the layer without showing it."
    "`:gpu` for a capture or replay, `:fallback` for direct drawing or skipped preparation." "(@ (list 'panel width height) (fn [] (draw-glass)))")
   (backdrop-blur (("bounds" "corner" "blur")) "Sample the last backdrop into a rounded rectangle. Use a nonnegative corner radius and a positive blur radius."
    "`:gpu` if drawn or `:fallback` if the area was left unchanged." "(@ panel 20 12)")
   (glass (("bounds" "corner" "blur" "color" "opacity")) "Blur a captured backdrop in a rounded rectangle, then add an RGB tint with opacity from 0 to 1. Draw controls afterward."
    "`:gpu` for blur or `:fallback` for opaque tint." "(@ panel 20 12 #x192336 0.7)")
   (shadow (("bounds" "corner" "blur" "color")) "Draw a soft shadow behind a rounded rectangle. Give a positive blur radius and an RGB color."
    "`:gpu` or `:fallback`." "(@ panel 20 16 #x151019)")
   (rectangle "Fill a layout rectangle with an RGB integer or gradient." "No useful value. Draws a rectangle." "(@ box #x152638)")
   (rounded-rect "Fill a layout rectangle using a corner radius and an RGB color or gradient."
    "No useful value. Draws a rounded rectangle." "(@ box 16 #x81eac1)")
   (linear-gradient "Use `:horizontal` or `:vertical` and two RGB colors. Alternatively give an angle in radians and 2–16 increasing stops of the form `(offset rgb [alpha])`."
    "A gradient paint." "(@ :vertical #x151624 #x593156)")
   (radial-gradient "Give a center and positive radius relative to the bounding box. Stops are increasing lists of offset, RGB and optional alpha."
    "A gradient paint." "(@ 0.5 0.5 0.6 '((0 #xffffff) (1 #xffffff 0)))")
   (sweep-gradient "Sweep clockwise from an angle in radians. Use a fractional center and increasing color stops from 0 to 1."
    "A gradient paint." "(@ 0.5 0.5 0 '((0 #x00ffaa) (1 #x6644ff)))")
   (fill-path "Fill a polygon given 3–512 lists of x and y coordinates and an RGB color or gradient."
    "No useful value. Draws a filled path." "(@ '((0 0) (32 16) (0 32)) #xffffff)")
   (asset-bytes "Read a packaged asset by its relative path." "A bytevector." "(@ \"art/cover.png\")")
   (make-bitmap "Copy a packed RGBA8 bytevector with four bytes per pixel. Use positive integer dimensions and at most 2,097,152 pixels."
    "A bitmap for drawing." "(@ 1 1 #vu8(255 128 0 255))")
   (bitmap-rgba "Copy an in-memory bitmap for export or a system media session. Editing the copy leaves the image unchanged."
    "A bytevector of packed RGBA8 pixels in row order." "(@ cover)")
   (bitmap? (("value")) "Test for an in-memory bitmap." "A boolean." "(@ cover)")
   (image "Stretch a packaged image or bitmap to fill a layout rectangle."
    "No useful value. Draws an image." "(@ \"art/cover.png\" box)")
   (image-size "Read the dimensions of a packaged image or bitmap." "Pixel bounds at the origin." "(@ \"art/cover.png\")")
   (image-region "Draw a source rectangle in image pixels into a destination rectangle. Supply an optional RGB tint."
    "No useful value. Draws the selected region." "(@ \"atlas.png\" source box #xffffff)")
   (fitted-image "Preserve aspect ratio. Use `:cover` to crop the center or `:contain` to show the entire image."
    "No useful value. Draws the fitted image." "(@ \"art/cover.png\" box :cover)")
   (masked-image "Apply a mask asset to the source image or bitmap. Use the mask's `:alpha` channel by default or choose `:luminance`."
    "No useful value. Draws the masked image." "(@ cover \"mask.png\" box :alpha)")
   (shader-image "Draw an image asset with a named shader and a list of four numeric uniform values."
    "`:gpu` or `:fallback`." "(@ \"tiles.png\" box \"swap\" '(1 1 0.5 1))")
   (image-effect "Apply `:grayscale` or `:invert` to an image asset while drawing."
    "`:gpu` or `:cpu`." "(@ \"art/cover.png\" box :grayscale)")
   (svg "Render a packaged SVG into a rectangle with an optional RGB tint."
    "No useful value. Draws the SVG." "(@ \"icons/play.svg\" box #xffffff)")
   (animation-info "Inspect a GIF asset before playback."
    "Three values, pixel bounds, frame count and duration in seconds."
    "(let-values ([(box frames duration) (@ \"art/pulse.gif\")])\n  (list frames duration))")
   (animated-image "Draw a GIF at a nonnegative elapsed time in seconds. By default playback loops. Pass `#f` to hold the last frame."
    "The zero-based index of the drawn frame." "(@ \"art/pulse.gif\" box elapsed #f)")
   (camera-preview "Draw the active camera preview in the given rectangle." "Whether a frame was drawn." "(@ area)")
   (label "Draw a string at x and y using a size, RGB color and optional font asset. For the default font use `#f`. Weights include `:normal`, `:medium`, `:semibold` and `:bold`."
    "No useful value. Draws the text." "(@ 16 24 20 #xffffff \"Today\" #f :medium)")
   (fit-text "Fit one line to a width using the chosen font and optional weight. Shorten it at a grapheme boundary and append an ellipsis if needed."
    "The fitted string, or an empty string if even the ellipsis would overflow." "(@ title 16 #f 180)")
   (measure-text "Measure a string with the size, optional font path and weight you will use to draw it."
    "A layout rectangle at the origin." "(@ 20 \"Today\" #f :medium)")))
