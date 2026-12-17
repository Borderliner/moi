# System preferences, browser links and camera access

Import `moi/system` for current OS preferences and browser handoff. Use the [capability matrix](capabilities.md) to check which implementations the app includes. These queries are synchronous. Read preferences on the application thread.

## Keep the display awake

Call `(system/keep-awake! owner enabled?)` from the application thread. [Reading](../examples/reading.moi) has an opt-in switch. A reader and a timer can each hold their own request.

```scheme
(system/keep-awake! 'reader #t)
(system/keep-awake! 'timer #t)
(system/keep-awake! 'reader #f)
(system/keep-awake! 'timer #f)
```

Use a stable symbol, fixnum or nonempty string per owner. The same request can be repeated safely. Release when the feature stops or its screen closes. The result is `#t` for an accepted request and `#f` for an unavailable host or a rejected change. The OS may still enforce a power policy.

By default moi allows normal screen sleep. On Android the display request pauses in the background and returns on resume. It requires no additional permission and does not keep a background process running. Desktop hosts release the request when the app loses keyboard focus or its windows are hidden. The host releases its own request on exit.

## Request an orderly exit

After completing any saves, call `(moi/request-quit!)` from an update or effect. A running host returns `#t` and exits through its usual polling loop. Repeated requests yield one `(stop)` event. A missing host returns `#f`. Pending work is not drained on quit. Keep normal mobile Back navigation separate from an explicit Quit action. An operating system can terminate a process without delivering `stop`.

## Follow system preferences

```scheme
(import
  moi/system
  moi/theme)

(defn palette []
  (if (eq? (system/appearance) 'dark) theme/night theme/day))

(defevent update [model event]
  (on (start)
    => (system/watch! #t) (palette))
  (on (system-changed)
    => (palette))
  (on (stop)
    => (system/watch! #f) model)
  (else => model))
```

You can also call these queries once at startup. Watching is off by default. When enabled, the active event loop compares appearance, motion, contrast, transparency, text scale and preferred languages about twice a second and again on resume. A change sends one `(system-changed)` message. Read the values you need. Preserve an explicit user choice when the system changes.

| Query | Result and fallback |
| --- | --- |
| `appearance` | `'light`, `'dark` or `'unknown`. Pick an app default for unknown. |
| `reduced-motion?` | Whether to limit motion. The view runtime already checks the OS setting. |
| `high-contrast?` | Whether to emphasize outlines and text contrast. |
| `reduced-transparency?` | Whether to avoid translucent layers. Built-in glass surfaces also become opaque for increased contrast. |
| `text-scale` | A positive multiplier, default 1.0. Apply it to type sizes independently of [window density](windows.md). |
| `locales` | Preferred language tags in OS order with region when available, for example `("fa-IR" "en-US")`. SDL may omit script or region. An empty list means no preferences were reported. |
| `locale` | The first tag, or `"und"` for an undetermined language. |

An unavailable accessibility preference defaults to `#f`. Windows reads app appearance, system animation and contrast settings, transparency and text scaling. Android uses the current resource configuration, animator settings and increased contrast on API 34 or later. macOS reads the app appearance and workspace accessibility settings. Linux reads available GNOME settings and falls back to SDL for appearance. Other desktop environments may expose fewer settings. Android and Linux have no separate transparency query in this release. macOS reports the default text multiplier.

## Open a web link

```scheme
(when (system/web-url? address)
  (system/open-url! address))
```

Call `open-url!` in response to a user action. It returns `#t` when the OS accepts the handoff. The browser may still fail to load the page. If the address is invalid, no handler is available or OS policy prevents launch, the call can return `#f`. Offer an app-specific fallback such as a selectable link.

`web-url?` checks the same syntax without launching anything. It accepts absolute HTTP or HTTPS addresses up to 8,192 printable ASCII characters, using DNS labels or IPv4, an optional numeric port from 1 through 65535, and percent-encoded paths, queries and fragments. Encode international domains as ASCII. Credentials, IPv6 literals, whitespace, malformed escapes and other schemes are rejected. This check does not establish trust in a destination.

Inbound [deep links](navigation.md#platform-delivery) arrive as `(open-url url)` events. Validate them against your app's routes. Network requests use [moi/http](async.md#http-and-https) and its separate transport rules. Opening a browser needs no network module.

## Request camera access

Opening a [camera](services.md#camera) already handles access. To show an explanation first or collect a result before opening, import `moi/permissions` together with `moi/camera`. Only the camera import adds the Android permission or macOS usage description. A release with just `moi/permissions` has no camera backend.

This example uses a status symbol as its model. Dispatch `'(ask-camera)` from the UI. A `pending` camera still needs to be polled. Close the device with `(camera/close!)` when leaving the preview.

```scheme
(import
  moi
  moi/camera
  moi/permissions)

(defn try-open-camera []
  (let ([devices (camera/devices)])
    (if (null? devices) 'unavailable (camera/open! (car devices)))))

(defevent update [model event]
  (on (ask-camera)
    => (moi/with-effects model (permissions/request 'camera)))
  (on (permission :camera result)
    when (memq result '(granted unavailable))
    => (try-open-camera))
  (on (permission :camera :denied)
    => :denied)
  (else => model))
```

Here `try-open-camera` and `show-alternative` are app functions. Check for an empty device list and handle the result of `camera/open!` even after a grant. For example, offer a file picker when capture is unavailable.

| Result | Meaning |
| --- | --- |
| `granted` | Access is allowed. Hardware might be missing or in use. |
| `denied` | Access is currently off. Android also reports this before the first request. Avoid repeatedly prompting after denial. |
| `prompt` | macOS has no decision yet. Only a status check returns this value. |
| `busy` | A request is in progress or its result awaits delivery. |
| `unavailable` | No explicit request is available. Windows and Linux enforce access when opening the device. This also covers a missing camera import or an unavailable OS service. |

`(permissions/status 'camera)` never prompts. `(permissions/request 'camera)` creates an effect. For a callback, use `(permissions/request! 'camera callback)` on the application thread. The callback receives the result symbol and may run immediately for busy or unavailable requests. Other results arrive through the running event loop. `(permissions/pending?)` reports a pending callback, including a [raw Android request](runtime.md). An implicit camera prompt may also make the status busy. Camera is the only portable permission kind in this release.
