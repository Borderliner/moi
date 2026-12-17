# Canvas and display

For monitors, fullscreen and secondary canvases, see [windows and displays](windows.md).

In `.moi`, import `moi/canvas` and `moi/layout`. In Scheme, import `(prefix (moi canvas) canvas/)` and `(prefix (moi layout) layout/)`. Call `(canvas/responsive!)` once before `moi/run` to draw in density-independent units across the whole window. The default keeps the 360 × 640 letterboxed canvas. Windows apps that opt in can resize their window.

A desktop app can request an initial size in logical units with `(canvas/window-size! 1024 740)` in its `start` handler. This centers a responsive Windows window and limits it to the usable display. Windows shows the window after the first successful frame, so intermediate startup sizes stay hidden. It returns `#f` on Android or when resizing is unavailable. Continue using the reported viewport as the user resizes the window.

Use `(canvas/viewport)` for backgrounds and `(canvas/safe-area)` for interactive content. Both return layout rectangles. Query them again when drawing or hit testing. Resize, scale, safe-area and renderer changes request a fresh frame. Tap events use the current logical coordinates. `(canvas/display-scale)` gives the pixel scale in responsive mode and 1 on the compatibility canvas.

SDL selects its rendering backend at startup. `(canvas/backend)` returns its name. `(canvas/accelerated?)` distinguishes SDL's accelerated backends from its software renderer. A driver or emulator may implement a graphics API in software. `(canvas/texture-limit)` returns the reported maximum texture dimension, or zero when unknown.

Android views report density together with system insets. To test a live change, switch a disposable emulator from 320 to 360 dpi while a responsive view is visible. A 220-unit element should grow from 440 to 495 pixels. Verify taps on both edges and restore the original density.

## Inspect a drawing

Use `canvas/region` inside a view painter to give a part of the drawing its own [picker destination](development.md#pick-a-control). For example, inside `view/paint-local` you can mark a badge in local coordinates.

```scheme
(let ([box (layout/bounds 8 8 64 24)])
  (canvas/region 'badge box
    (canvas/rounded-rect box 12 #x92f4cd)))
```

Choose a string, symbol or exact integer with a unique printed name within the node. The inspector uses the current canvas transform, opacity, screen clip and visible node bounds. It tests overlapping regions in reverse declaration order. The outline shows the enclosing rectangle, even for rotated drawings. Regions add no controls or input handlers. Keep the key and bounds free of side effects. Standalone builds evaluate only the body and return its values.

## Choosing a renderer

Set `"renderer": "gpu"` in `moi.json` or run `moi build Counter --renderer gpu`. The command-line selection overrides the project for that build. The choices are `default` (SDL's normal selection), `gpu` (SDL GPU with the same canvas operations) and `software`. The `MOI_RENDERER` environment variable can override the packaged choice for a desktop process.

On GPU startup failure, moi retries SDL's normal selection, then software. Check `(canvas/backend)` or the startup log to see what actually ran. A renderer reset invalidates cached textures. An unrecoverable device-loss event switches to a software renderer and redraws using the current model, viewport and UI state. On Windows, run `moi test --suite renderers --require-gpu` to exercise readback, forced loss and a missing driver.

## Image filters

Use `(canvas/image-effect "art/robot.png" box 'grayscale)` or `'invert` in place of `canvas/image`. The filter affects that draw alone. It preserves alpha, clipping and transforms and returns `'gpu` for a fragment shader or `'cpu` for a cached, filtered copy. The latter shares the texture cache's pixel budget.

The native build compiles GLSL to SPIR-V with the Android NDK and HLSL to DXIL with the Windows SDK. If a shader compiler or a matching GPU backend is unavailable, the CPU path stays usable. Run the renderer checks once with the default GPU driver and once with `SDL_GPU_DRIVER=vulkan` on a Windows machine with Vulkan support.

On macOS, the built-in panel and image filters embed Metal Shading Language source. SDL's Metal backend compiles it on demand.

### Project shaders

Place fragment programs directly in the project's `shaders/` folder. Use a matching basename for `swap.frag` (GLSL for Vulkan) and `swap.hlsl` (HLSL for Direct3D 12). See the [GLSL](../tests/shaders/swap.frag) and [HLSL](../tests/shaders/swap.hlsl) fixtures. The build invokes the NDK's `glslc` and, for HLSL on Windows, the Windows SDK's `dxc`. Rebuild after changing shader code.

On macOS use [swap.metal](../tests/shaders/swap.metal). The CLI invokes `xcrun metal` and `xcrun metallib` from the selected Xcode toolchain and ships only the compiled variant. Use entry point `main0`, color and UV at `user(locn0)` and `user(locn1)`, and slot 0 for each of the texture, sampler and uniform buffer.

```scheme
(canvas/shader-image "tiles.png" box "swap" '(1 1 .5 1))
```

The PNG supplies the first sampler. The fragment program receives vertex color and texture coordinates followed by a single four-float uniform block. Multiply by vertex color to respect tint and opacity. Entry point `main` uses texture and sampler slot 0 in space 2, and uniform slot 0 in space 3. Supply the program name without a file extension. Bytecode is limited to 1 MiB per program per backend.

The call returns `'gpu` when the program ran and `'fallback` when it drew the original image because the backend or variant was unavailable. The renderer caches up to 16 programs. Changing uniforms on a program can flush pending work, so group draws with the same settings. Only bundle shader code you control.

## Drawing

```scheme
(canvas/clip (canvas/safe-area)
  (fn []
    (canvas/translate 20 24
      (fn []
        (canvas/rounded-rect (layout/bounds 0 0 160 60) 18
          (canvas/linear-gradient 'horizontal #x65f7cc #x69c7ff))
        (canvas/fill-path '((20 14) (38 30) (20 46)) #x142134)))))
```

Use `rectangle`, `rounded-rect` and `fill-path` with an RGB integer or a two-stop `horizontal` or `vertical` gradient in local coordinates. A path is one simple polygon of 3–512 distinct points in either winding. The contour closes automatically. Concave polygons work. Holes, intersecting edges and degenerate contours are unsupported.

`translate x y`, `scale sx sy`, `rotate radians`, `opacity amount` and `clip bounds` each take a final zero-argument procedure. Nested transforms compose in local space. Positive rotation is clockwise. Clip rectangles intersect in canvas space and stay fixed when the content moves. Opacity multiplies each draw's alpha in the range 0–1. All scopes unwind on exceptions. These settings apply to canvas operations. The original drawing functions in `(moi)` keep their own behavior.

Run `moi test --suite canvas` for a Windows software-renderer pixel test.

### Color stops

Use `(canvas/linear-gradient 'vertical start end)` for a two-color fill. Rectangles, rounded rectangles and closed paths also accept stops.

```scheme
(def sky '((0 #x1b274f) (.58 #x994870) (1 #xffc27a)))
(canvas/rounded-rect card 18 (canvas/linear-gradient .6 sky))
(canvas/rectangle glow (canvas/radial-gradient .4 .3 .65 '((0 #xffeeac) (1 #xffeeac 0))))
(canvas/rectangle dial (canvas/sweep-gradient .5 .5 0 sky))
```

Use two to sixteen `(offset rgb [alpha])` entries. Offsets must increase strictly and stay between 0 and 1. Alpha defaults to one. The first and last colors extend to the edges. Linear direction accepts `'horizontal`, `'vertical` or clockwise radians from the positive x-axis. Radial and sweep centers use fractions of the shape's bounding box. Radial distance uses that same coordinate space, so a nonsquare box gives an ellipse. A sweep makes one clockwise turn from its starting angle.

The renderer caches a 256-sample color field for each definition, shared across shapes and destination sizes. Prefer a stable ramp for motion. Rotating or translating a shape reuses its ramp, while changing its stops each frame creates a new texture.

### Scoped drawing

Use `canvas/with` to nest transformations without writing a callback at each level. The first scope is outermost. The five keywords inside the list are unprefixed, even when a local variable has the same name.

```scheme
(canvas/with ([clip area] [translate x y] [rotate angle]
         [scale zoom zoom] [opacity alpha])
  (draw-shadow)
  (canvas/image "balloon.png" bounds))
```

Each scope uses its existing procedure and restores the previous state when the body returns or raises. The body can contain multiple expressions. Unknown operations and incorrect argument counts are expansion errors.

## Project assets

Put files for distribution in the project's `assets/` directory. A build copies them into `content/` beside the Windows executable or `assets/content/` inside the APK, preserving subdirectories. Keep private data outside this directory. Links are rejected. Use ordinary filenames without a leading dot. The builder checks packaged Android files against their inputs. Rebuilding replaces the target's generated content directory. Standalone scripts do not collect nearby files.

For pixels decoded at runtime, `(canvas/make-bitmap width height rgba)` copies a tightly packed bytevector of red, green, blue and alpha bytes into an immutable bitmap. `(canvas/bitmap-rgba bitmap)` returns a fresh packed RGBA8 copy for export or integration with other services. Pass the bitmap to `image`, `image-size`, `image-region`, `fitted-image` or `masked-image` in place of the PNG name. Mask assets must match the bitmap dimensions. Keep the bitmap in the model while it is needed so the renderer can restore it after texture eviction.

Use `(canvas/image "art/robot.png" box)` to draw a PNG into a layout rectangle. `(canvas/image-size "art/robot.png")` returns a rectangle rooted at zero with the original pixel dimensions. Textures load on demand. The renderer keeps up to 128 recently used textures totaling at most 2,097,152 pixels (about 8 MiB at four bytes per pixel, excluding decoding, driver and upload overhead). A larger single image raises a Scheme error. Use `(canvas/asset-bytes "data/info.json")` for raw files up to 32 MiB. Names use forward slashes relative to the project assets directory. Absolute paths, empty segments and dot-prefixed segments are invalid.

### Cropping, masks and compositing

```scheme
(canvas/image-region "tiles.png" (layout/bounds 32 0 32 32) icon #x88eace)
(canvas/fitted-image "cover.png" card 'cover)
(canvas/masked-image "photo.png" "frame.png" card 'alpha)
(canvas/with ([composite 'add] [opacity .3])
  (canvas/image "glow.png" card))
```

`image-region` takes a source rectangle in PNG pixels, a destination rectangle and an optional RGB tint multiplied into the source. `fitted-image` centers a PNG. Choose `'contain` to preserve the entire image or `'cover` to center-crop it. Combine the usual translate, rotate and scale scopes for reflections or rotation around a pivot.

`masked-image` combines two equal-sized PNGs. The default `'alpha` channel multiplies the image’s existing alpha by the mask’s alpha. `'luminance` also weights it by mask brightness. The result shares the texture cache.

`composite` applies to each canvas draw inside the scope. Modes are `'over` (the default), `'add`, `'multiply` and `'copy`. Copy replaces the destination, including alpha where the target supports it. Nest a different scope to override the mode. After the scope the previous mode is restored, including on an exception.

### SVG and animated GIF

A project with `.svg` or `.gif` assets links the SVG and GIF decoders from [SDL3_image 3.4.10](https://github.com/libsdl-org/SDL_image/releases/tag/release-3.4.10). Run `moi setup` to update an older SDK. Rebuild when adding the first such file. Apps without these assets leave the decoders out. Use small, trusted project assets.

```scheme
(canvas/svg "art/mark.svg" (layout/bounds 16 24 96 96))
(let-values ([(bounds frames seconds) (canvas/animation-info "art/pulse.gif")])
  (canvas/animated-image "art/pulse.gif" destination (min elapsed seconds) #f))
```

`svg` fits and centers a static vector image inside the destination, rasterizing it for the display scale and current transform. The optional third argument multiplies the raster’s RGB channels, so a white icon can take any theme color. The cache key includes the raster size and is shared across tints. Axis-aligned SVGs at their raster size align to device pixels after translation to keep small icons sharp. Convert text to outlines and use SVG paths and fills. Browser scripts, external styles and animation are outside the supported subset.

`animation-info` returns the GIF pixel bounds, frame count and duration in seconds. `animated-image` draws the frame for the supplied elapsed seconds and returns its zero-based index. It loops by default. Pass `#f` as the final argument to hold the last frame. Schedule updates in the app while motion is wanted and use elapsed time zero for a static preview. No implicit timer runs. Frames with no delay use 100 ms.

Both formats accept up to 8 MiB per file. An SVG raster fits the two-megapixel texture budget. The GIF decoder retains up to four clips with at most 256 frames per clip and a total of 2,097,152 decoded pixels across cached clips. Uploaded frames share the regular texture cache. A cache miss decodes on the drawing thread, so avoid large animations on a critical frame.

## Backdrop blur, glass and shadows

```scheme
;; Once at startup
(canvas/responsive!)
;; In the frame callback
(def panel (layout/bounds 36 96 288 120))
(canvas/backdrop #x141326
  (fn []
    (canvas/rectangle (canvas/viewport)
      (canvas/linear-gradient 'horizontal '((0 #x903868) (.55 #x33478b) (1 #x151331))))))
(canvas/opacity .2 (fn [] (canvas/shadow (layout/bounds 36 104 288 120) 22 12 #x090018)))
(canvas/glass panel 22 8 #xffffff .88)
(canvas/label 56 136 22 #x201730 "Good morning")
```

`backdrop` clears the frame and calls the drawing procedure once. Use it at the start of the frame. Nested captures raise an error. On the responsive SDL GPU canvas it retains the background in one reusable RGBA texture, up to 4,194,304 pixels (16 MiB of pixel data). Larger windows, unavailable shaders and other renderers draw straight to the window. No pixels travel back to the CPU.

For static artwork, use `(canvas/backdrop color key draw)`. Supply an immutable key covering every drawing input, such as `(list 'cover album-id width height)`. The GPU can replay the last successful capture without calling `draw` when the key compares equal and the color, canvas state, scale and output size still match. Keep side effects and moving content outside this callback. A new key, missing texture, failed draw, `#f` key or fallback renderer causes a fresh draw. The two-argument form always draws.

When the GPU reuses a keyed backdrop, it can cache one blur radius of at least 16 physical pixels on both axes. It filters at a quarter of the width and height, then samples that layer as panels move. This costs about 0.60 MiB for a 1080 × 2340 surface. Fine detail behind the glass may look slightly softer. Panel edges, controls and text remain at full resolution. Other radii use direct sampling. Recapturing the background invalidates the filtered layer.

Use `backdrop-layer` for a stationary decoration over a keyed backdrop. Put changing controls, video and scrolling content outside the callback.

```scheme
(canvas/backdrop #x141326 cover-id draw-cover)
(canvas/backdrop-layer (list 'panel width height day?)
  (fn [] (draw-panel width height day?)))
(draw-rows)
```

The GPU caches one transparent, full-resolution layer in addition to the backdrop. This costs about 9.64 MiB at 1080 × 2340. Use ordinary source-over drawing inside it. Include every changing input in the immutable key. Transform, clip, opacity and backdrop changes invalidate the result. Draw moving panels directly until they settle. Captures cannot nest.

`(canvas/backdrop-layer key 'prepare draw)` prepares the same layer without displaying it. Use the same coordinates and clip as the later draw. Both forms return `'gpu` on capture or reuse. A missing keyed backdrop, a false key or an unsupported renderer returns `'fallback`. The usual form then draws directly and preparation skips the callback.

`backdrop-blur` takes a rectangle, corner radius and positive sampling radius in logical units. It draws a rounded, 13-sample blur of the last completed backdrop in this frame, including translation and axis-aligned scaling. Both shaders use a center tap and two rings of fixed offsets, avoiding trigonometry per pixel. Rotation, a missing capture or an unsupported renderer leaves the area alone. `glass` adds an RGB tint and opacity from 0 to 1. Its fallback fills the shape with an opaque tint. Draw text and controls after the glass. Overlapping panels sample the original scene, so glass can cover intervening drawings. For adaptive surfaces including reduced transparency, see [themes](themes.md).

`shadow` takes a rectangle, corner radius, positive spread and RGB color. Offset its rectangle to place the shadow and use `opacity` to soften it. The GPU computes coverage by distance from the rounded edge in a single draw. Other renderers use four translucent shapes. Include the spread in your clip. All four operations return `'gpu` or `'fallback`.

## Unicode labels

```scheme
(def hello "سلام دنیا")
(def box (canvas/measure-text 24 hello))
(canvas/label (- 180 (/ (layout/width box) 2)) 48 24 #x9bf1c9 hello)
(canvas/label 16 104 18 #xffffff "Custom type" "fonts/regular.ttf")
(canvas/measure-text 18 "Favorite" #f 'medium)
(canvas/label 16 136 18 #xffffff "Favorite" #f 'medium)
```

`label` takes the top-left position, size in logical units, RGB tint, text and optional font asset path. `measure-text` takes the size, text and the same optional font. It returns a layout rectangle at zero including the rasterizer's padding. Measuring a string does not upload a texture. Center with these dimensions and remeasure on display changes.

Both calls accept a final weight after the font path. Use `#f` for the system font.
Weights are `normal` (the default), `medium`, `semibold` and `bold`. The native
renderer selects an available face. On Android 8, semibold falls back to bold
and medium uses the system medium family or the supplied font file. Measure
and draw with the same size, font and weight.

On Windows the renderer places unscaled, axis-aligned labels on physical pixel boundaries after translation. DirectWrite supplies grayscale coverage without additional screen contrast enhancement. This keeps small labels consistent at fractional display scales. Text metrics can shift slightly with display scaling, so measure labels with the same size and font used for drawing.

Shaping and font fallback use DirectWrite on Windows. Android uses `BoringLayout` metrics for simple labels and `StaticLayout` for complex text and cursor positions. It keeps up to 24 paint styles and eight short complex measurements per activity. Metrics and available glyphs vary by device. Supply a TTF or OTF asset for a specific typeface. Use one face per file. Color emoji keep their native colors when the system has a matching color font. In a label such as `(canvas/label 16 104 22 #x203047 "Hello 👋")` the tint applies to ordinary text. A device without a matching font can show monochrome glyphs or missing characters. These operations target short labels. They do not provide paragraph editing or configurable wrapping. The 8192-character limit, maximum raster font size of 1024 pixels and texture budget apply. Ordinary text reuses a single cached mask across tints and positions. Lines containing color glyphs cache a separate texture for each foreground color at the current pixel scale.
