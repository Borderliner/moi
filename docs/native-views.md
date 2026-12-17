# Android view providers

Use a native view when an installed SDK owns a real Android control. For ordinary labels, fields, animation and scrolling, [moi views](ui.md) keep the same rendering and input behavior across platforms. The Android adapter is experimental. It is absent unless a selected package declares providers. Windows, Linux and macOS have no embedded view backend.

## Choose a placement

| Need | Use | Layout owner |
| --- | --- | --- |
| An inline widget or a map in a scrolling column | `(view/size 220 50 (view/native-view :preview "tile" "day"))` | The tree allocates an ordinary rectangle. The platform child sits above the SDL pixels there. |
| A floating Android control | Place a sized `view/native-view` in a `view/stack` using `view/at`. | The stack reserves no extra sibling space. Keep the area underneath clear of other actions. |
| A footer which only occupies space after loading | `(view/native-dock :footer "tile" "day")` as a child of a root stack | The marker has zero size. Android measures the provider and reserves the actual bottom strip outside the SDL surface. Only one dock can be mounted. |
| A platform dialog or checkout flow | A provider may present its own Android dialog from the current activity. | The provider must dismiss it and release callbacks on close. A dialog is a separate Android window. |
| A composited texture, shader, shared transition or video surface | [Canvas](canvas.md) or a specialized rendering plugin | An Android child cannot be sampled as part of the SDL scene. |

Check `(view/native-views?)` to choose a fallback before creating elements. It reports whether the compiled host includes the adapter. An unknown provider emits an error. For two products with the same UI, let each package register the same logical name and use [one flavor per provider](distribution.md#distribution-flavors). Never select both owners.

The first argument is a stable key within its parent. Use distinct keys when your reducer must tell events apart. The second and third arguments are a provider name and a public settings string. For structured settings encode JSON. Pass the application’s palette or other preferences explicitly. The host forwards the resolved RTL flag. Changing settings updates an existing mount. Moving a keyed sibling preserves it. Removing it, changing provider or changing placement invalidates its channel. Reusing the same key later creates a fresh instance.

```scheme
(defevent update [model event]
  (on (native-view key kind data width height)
    => (handle-widget model key kind data width height))
  (else => model))
```

Events enter the usual app-thread reducer. `kind` and `data` are strings. The host uses `"size"` for changes in full size, rounded to integer Android dp, and `"error"` for provider failures. Other events carry zero sizes. Inline sizes describe the allocated box before clipping. Use explicit constraints for inline views. A provider with an asynchronous natural size can send an event and the reducer can update the next layout. Keep side effects out of the view function.

## Implement a provider

Declare both the Java source path on each supported Android target and a mapping such as `"views": {"tile": "demo.ocean.Tile"}` in [native.android](libraries.md#android-plugin-fields). The CLI generates a factory with direct constructor calls only for selected providers. A class must implement [MoiView](../platforms/android/app/src/views/java/org/moi/scheme/MoiView.java) with a public no-argument constructor. See [the working implementation](../tests/fixtures/distributions/sample-ocean/native/android/java/demo/ocean/Tile.java).

1. `mount(activity, channel)` returns one unattached Android View. It runs after SDL installs content in the started activity. Set a natural or explicit pixel size for docks. Convert dp with the current density. For inline views the host assigns the size.
2. `update(settings, rtl)` runs on first configuration and changes. Call `channel.ready(true)` after a successful load. Use `ready(false)` on failure or to release dock space while retaining the provider. Inline visibility leaves its layout box intact. Remove the element to release that space.
3. `resume`, `pause` and `configurationChanged` follow activity lifecycle and configuration. Recompute density-dependent sizes in the last callback. A hidden or clipped child remains mounted. Android can kill a process without calling close. Keep durable state outside the view.
4. `close()` follows invalidation on removal or destruction. Cancel work, remove listeners and discard activity, child and dialog references. Keep long-lived workers independent of activities. A channel holds a weak reference to its slot. `alive()` is a hint, never a lifetime guarantee.

Provider methods run on Android’s UI thread. From workers use `channel.onUi(work)` for short UI work. It rejects a closed channel or more than 32 pending jobs per instance. Queued work is canceled on removal. `channel.emit(name, data)` returns false on disposal, overflow or invalid length. Names have at most 64 UTF-16 units. The encoded JSON message must fit in 4095 UTF-8 bytes. The event queue has 32 slots per process. Coalesce progress notifications and retain authoritative state separately. The API does not guarantee delivery of purchases or other durable transactions. No worker calls Chez. A wakeup triggers the SDL thread, which rejects events from retired instances.

## Geometry and interaction limits

- Only changed snapshots cross JNI. The sender coalesces pending layouts on the way to Android. A scene has at most 64 views and 256 KiB. Settings have at most 8192 Scheme characters. A native view can lag a moving SDL frame.
- The host clips inline controls to their scroll and explicit clip ancestors, surface coordinates and usable window edges. Native children receive Android touch, focus, accessibility and gestures directly. There is no synthesized duplicate actionable node. Nested native scrolling, cross-layer keyboard traversal and TalkBack reading order require app-specific testing.
- Inert or disabled native nodes are hidden, including a modal’s underlying page. Arbitrary SDL siblings cannot draw above an Android child. Hide the child during a custom transition if it must pass behind SDL. Rounded clips, affine transforms, opacity, glass sampling, offscreen captures and SurfaceView composition are unsupported. No renderer-specific texture access is required.
- The dock clears system bars, cutouts and mandatory gestures on API 30+. Ordinary back-swipe regions remain tappable. It collapses during keyboard display, on pause and when it cannot fit. Inline children are clipped against the IME. API 26–29 use the visible window frame and a keyboard estimate. Read the resulting [surface-relative insets](ui.md) once. Do not subtract the dock height or the bottom system bar again.
- The [example and verification steps](../tests/fixtures/distributions/README.md) use synthetic buttons. Provider-specific advertising, billing, privacy, policy and credential handling stay outside the framework.
