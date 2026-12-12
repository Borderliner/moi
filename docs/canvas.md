# Canvas and display

Import `(prefix (moi canvas) c:)` and `(prefix (moi layout) l:)`. Call `(c:responsive!)` once before `moi:run` to draw in density-independent units across the whole window. The default keeps the 360 × 640 letterboxed canvas. Windows apps that opt in can resize their window.

Use `(c:viewport)` for backgrounds and `(c:safe-area)` for interactive content. Both return layout rectangles. Query them again when drawing or hit testing. Resize, scale, safe-area and renderer changes request a fresh frame. Tap events use the current logical coordinates. `(c:display-scale)` gives the pixel scale in responsive mode and 1 on the compatibility canvas.

SDL selects its rendering backend at startup. `(c:backend)` returns its name. `(c:accelerated?)` distinguishes SDL's accelerated backends from its software renderer. A driver or emulator may implement a graphics API in software. `(c:texture-limit)` returns the reported maximum texture dimension, or zero when unknown.

## Drawing

```scheme
(c:clip (c:safe-area)
  (lambda ()
    (c:translate 20 24
      (lambda ()
        (c:rounded-rect (l:bounds 0 0 160 60) 18
          (c:linear-gradient 'horizontal #x65f7cc #x69c7ff))
        (c:fill-path '((20 14) (38 30) (20 46)) #x142134)))))
```

Use `rectangle`, `rounded-rect` and `fill-path` with an RGB integer or a two-stop `horizontal` or `vertical` gradient in local coordinates. A path is one simple polygon of 3–512 distinct points in either winding. The contour closes automatically. Concave polygons work. Holes, intersecting edges and degenerate contours are unsupported.

`translate x y`, `scale sx sy`, `rotate radians`, `opacity amount` and `clip bounds` each take a final zero-argument procedure. Nested transforms compose in local space. Positive rotation is clockwise. Clip rectangles intersect in canvas space and stay fixed when the content moves. Opacity multiplies each draw's alpha in the range 0–1. All scopes unwind on exceptions. These settings apply to canvas operations. The original drawing functions in `(moi)` keep their own behavior.

Run `pwsh -File tests/canvas.ps1` for a Windows software-renderer pixel test.

## Project assets

Put files for distribution in the project's `assets/` directory. A build copies them into `content/` beside the Windows executable or `assets/content/` inside the APK, preserving subdirectories. Keep private data outside this directory. Links are rejected. Use ordinary filenames without a leading dot. The builder checks packaged Android files against their inputs. Rebuilding replaces the target's generated content directory. Standalone scripts do not collect nearby files.

Use `(c:image "art/robot.png" box)` to draw a PNG into a layout rectangle. `(c:image-size "art/robot.png")` returns a rectangle rooted at zero with the original pixel dimensions. Textures load on demand. The renderer keeps up to 64 recently used textures totaling at most 2,097,152 pixels (about 8 MiB at four bytes per pixel, excluding decoding, driver and upload overhead). A larger single image raises a Scheme error. Use `(c:asset-bytes "data/info.json")` for raw files up to 32 MiB. Names use forward slashes relative to the project assets directory. Absolute paths, empty segments and dot-prefixed segments are invalid.
