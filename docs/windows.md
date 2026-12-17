# Windows and displays

This guide covers application windows across platforms. For Windows x64 setup, see [installing the SDK](../README.md#installation) and [distributing a Windows project](distribution.md#windows). Use the [capability matrix](capabilities.md) when a feature needs a desktop window manager.

Call `(window/watch-drops! #t)` to receive desktop file and text drops in the update function. Each event has the form `(drop window-id kind data)`. Collect items between `begin` and `complete`. The item kinds `file` and `text` carry a path or text string. Other kinds carry an empty string. A cancelled drag can end with no items. Treat the data as untrusted and check paths before opening files. Pass `#f` to stop receiving drops. Android returns `#f` and apps can offer the [document picker](documents.md).

Use `moi/window` for the application window and `moi/display` for monitors. Both are core libraries. Call their operations on the SDL thread. IDs are positive integers valid for the current process. A closed window or disconnected monitor invalidates its ID.

```scheme
(import
  moi/window
  moi/display
  moi/canvas)

(defn show-preview [preview]
  (window/paint! preview #x192335
    (fn []
      (canvas/label 20 24 20 #xffffff "Print preview"))))
```

In your start handler, call `(window/open! "Preview" 480 320)` and store the resulting ID in your model. Draw from your view with `(show-preview preview)`. A new desktop window stays hidden until its first successful frame. Call `(window/close! preview)` when finished. Remove the ID from the model on a `(window id closed 0 0)` event from the system close button. The primary window belongs to the application. Its close button stops the application.

Each secondary window owns its SDL renderer, textures and effects. `paint!` clears the background to an RGB integer and presents after the drawing procedure returns. It restores the primary canvas on errors. Do not nest calls. Use canvas drawing in these windows. The widget tree, keyboard text input, accessibility tree and media plugins belong to the primary window. All windows share one model and event loop. See the [two-window probe](../tests/services/windows.ss).

## Units and state

- `(window/primary)` identifies the main window. Query `title`, `state`, `visible?`, `focused?`, `on-top?`, `bounds`, `pixel-size`, `scale` and `display-id` with a window ID.
- `resize!` and `open!` take logical dimensions. `move!` and `bounds` use desktop coordinates, which may have negative origins. `pixel-size` reports physical drawable pixels. `canvas/viewport` and `canvas/safe-area` reflect the current drawing window. The primary canvas still starts in 360 × 640 compatibility mode unless you enable `canvas/responsive!`.
- Desktop operations include `title!`, `show!`, `hide!`, `raise!`, `on-top!`, `maximize!`, `minimize!` and `restore!`. Window managers may restrict placement or focus. `(window/fullscreen! (window/primary) #t)` requests fullscreen on every platform. Pass `#f` to exit. Requests return a boolean and may take effect asynchronously.
- Android provides the activity window. `open!` returns `#f`. Use `(window/orientation! 'auto)`, `'portrait` or `'landscape` on Android. System policy, multi-window mode or the device may override the request. Desktop returns `#f`.
- `(display/all)` lists monitors. Query `name`, `bounds`, `usable-bounds`, `scale`, `orientation` and `refresh-rate` with a monitor ID. `(display/primary)` returns the primary monitor. Missing metrics return `#f` or the orientation symbol `unknown`. Use the window's scale when drawing on mixed-DPI desktops.

## Drawing a desktop title bar

Call `window/titlebar!` in the start handler of a responsive app. Keep the result in your model and draw the header only on success. The OS handles dragging within the strip. Its height and the widths reserved at the left and right for interactive controls are integers in logical units. Repeating the call updates these regions.

```scheme
(defn enable-header []
  (let* ([id (window/primary)] [mac? (eq? (system/platform) 'macos)])
    (and (window/titlebar! id 56 (if mac? 86 0) (if mac? 100 240))
      (begin (window/minimum-size! id 390 360) #t))))
```

Import `moi/system` and `moi/window` for this example. The two-argument form `(window/titlebar! id 56)` makes the whole strip draggable. Reserve every interactive area, including hover targets. Drag regions receive system gestures in place of app pointer events.

- On Windows and Linux, draw labeled, keyboard-accessible buttons for minimize, maximize or restore, and close. Use `moi/request-quit!` to close the primary window. Leave room along the outer five logical units for resizing. Snapping and title bar gestures depend on the window manager.
- On macOS, draw into the transparent title area. Leave the top left clear for the system window buttons. AppKit handles resizing, zoom and Spaces.
- Hide the header during fullscreen playback. Hit testing automatically suspends while fullscreen. Use `window/watch!` and check `window/state` after state changes.
- Pass `(window/titlebar! id #f)` to restore the system frame. Make changes outside fullscreen and secondary painting. Unsupported backends, Android and stale IDs return `#f`. The default for every window is the system frame.

See [Sona](../examples/sona/) for a header shared with playback actions.

## Events

Call `(window/watch! #t)` to receive primary window and display changes in your update function. Disable them with `#f`. Secondary windows always send their own events. Handle unknown kinds by returning your current model.

| Event | Meaning |
| --- | --- |
| `(window id resized w h)`, `(window id pixels w h)` | Window dimensions or drawable pixels changed. |
| `(window id moved x y)`, `(window id display monitor 0)` | Position or hosting display changed. |
| `(window id kind a b)` | On `shown`, `hidden`, `exposed`, `insets`, `scale`, `minimized`, `maximized`, `restored`, `fullscreen` or `windowed`, query the updated state. |
| `(window id kind x y)` | Secondary `press`, `release` and `motion` use logical coordinates. `wheel` uses thousandths of a scroll step. |
| `(window id kind key modifiers)` | Secondary `key-down` or `key-up` with SDL key and modifier values. |
| `(display id kind a b)` | On `connected`, `disconnected`, `moved`, `orientation`, `scale`, `usable-bounds` or `mode`, enumerate displays again. Treat the two trailing SDL values as hints. |
