# Native capabilities

**Embedded controls** are a separate experimental [view host](native-views.md). Use `(view/native-views?)` with `moi/view`. It is available on Android builds that select a view provider. Windows, Linux and macOS return false. This checks the adapter, independent of the service matrix or a particular provider’s readiness.

A target can support a native service while a particular build omits it or a device denies access. Check the target when choosing dependencies, the built application when presenting controls and the operation result before updating your model. [Package target lists](libraries.md) apply separately.

Import `moi/system` to decide which controls to show or inspect a target from a tool. The queries read a small build description and a Scheme table. They never start a service, scan devices, prompt for a permission or add optional modules.

```scheme
(import
  moi
  moi/system)

(defn completion-effects []
  (if (system/supports? 'haptics)
      (list (moi/haptic-effect))
      '()))
```

- `(system/platform)` returns the running target symbol. It returns `#f` in plain Chez.
- `(system/capabilities)` lists every known capability, including missing implementations.
- `(system/capability-status 'http 'macos)` reports the platform contract, here `supported`. Omit the target for the running platform. In plain Chez an omitted target gives `unavailable`.
- `(system/linked-modules)` lists optional native modules compiled into this app. Core services, third-party packages and installed hardware are separate. A development host may include more modules than a release. Plain Chez returns an empty list.
- `(system/supports? 'http)` returns true for a supported or experimental implementation included in this app. It returns false in plain Chez. For stable implementations only, also require `(eq? (system/capability-status 'http) 'supported)`.

Use symbols exactly as listed. Unknown capabilities and explicit unknown targets raise errors so misspellings surface immediately. The two list queries return fresh lists.

## Platform matrix

**Supported** means moi provides the backend. **Experimental** means an adapter exists with limited validation or behavior. **Unavailable** means the operation does not apply to the target. **Unimplemented** marks a missing backend, including placeholder functions. These states describe the SDK's implementations. An optional module must also be selected by the app's imports or assets. An unsupported import can fail the build even inside an unreachable branch.

| Capability | Module | windows | android | linux | macos |
| --- | --- | --- | --- | --- | --- |
| `rendering` | core | supported | supported | supported | supported |
| `text` | core | supported | supported | supported | supported |
| `accessibility` | core | supported | supported | experimental | experimental |
| `appearance` | core | supported | supported | supported | supported |
| `accessibility-preferences` | core | supported | supported | supported | supported |
| `locale` | core | supported | supported | supported | supported |
| `keep-awake` | core | supported | supported | supported | supported |
| `open-url` | core | supported | supported | supported | supported |
| `files` | core | supported | supported | supported | supported |
| `clipboard` | core | supported | supported | supported | supported |
| `battery` | core | supported | supported | supported | supported |
| `accelerometer` | core | experimental | supported | unimplemented | unimplemented |
| `gyroscope` | core | experimental | supported | unimplemented | unimplemented |
| `haptics` | core | unimplemented | supported | unimplemented | experimental |
| `android-permissions` | core | unavailable | supported | unavailable | unavailable |
| `windows` | core | supported | supported | supported | supported |
| `notifications` | core | experimental | supported | experimental | experimental |
| `share-sheet` | core | experimental | supported | unavailable | experimental |
| `menu-bar` | core | supported | unavailable | unavailable | supported |
| `context-menu` | core | supported | unavailable | experimental | supported |
| `tray` | core | experimental | unavailable | experimental | experimental |
| `drag-and-drop` | core | supported | unavailable | supported | supported |
| `custom-titlebar` | core | supported | unavailable | experimental | experimental |
| `multiple-windows` | core | supported | unavailable | supported | supported |
| `displays` | core | supported | supported | supported | supported |
| `orientation-lock` | core | unavailable | supported | unavailable | unavailable |
| `file-dialogs` | core | supported | supported | supported | supported |
| `documents` | core | supported | supported | supported | supported |
| `persisted-grants` | core | unavailable | supported | unavailable | unavailable |
| `camera-permission` | camera | unavailable | supported | unavailable | supported |
| `camera` | camera | supported | supported | experimental | experimental |
| `gamepad` | gamepad | supported | supported | experimental | experimental |
| `database` | database | supported | supported | supported | supported |
| `svg` | images | supported | supported | supported | supported |
| `gif` | images | supported | supported | supported | supported |
| `http` | network | supported | supported | supported | supported |
| `websocket` | network | supported | supported | supported | supported |
| `media-session` | session | unavailable | supported | unavailable | unavailable |
| `playback` | playback | supported | supported | experimental | experimental |
| `media-metadata` | metadata | supported | supported | experimental | experimental |
| `cover-art` | metadata | supported | supported | experimental | experimental |

## Operational limits

- Always handle operation results. A linked camera can have no devices or be denied permission. The pinned SDL builds for Linux and macOS have no device sensor backend. Where a backend exists, a sensor can still be absent, a battery unknown and a clipboard empty. Haptics refers to device feedback, separate from controller rumble.
- [Windows and displays](windows.md) covers the primary window on every target. Extra canvas windows are desktop-only. Window placement and orientation requests depend on system policy.
- `files` covers application storage. [moi/documents](documents.md) covers native dialogs, device directories and user-selected files. Persisting a grant requires Android provider support.
- HTTP and WebSocket support depends on the network module. A successful capability query says nothing about connectivity or server responses.
- `moi-playback` enables playback. `moi-metadata` enables tags and embedded artwork independently. The compatibility import `moi/playback` selects both. Linux and macOS playback require a provider such as moi-mpv. Codec support, track contents and artwork vary by file and provider. The module list does not identify a particular decoder.

See [service APIs](services.md) and the [native layout](../native/README.md). The [catalog](../scheme/moi/private/capabilities.sls) drives the public queries and the desktop build. The host tests compare every matrix row with that catalog.

## Conformance checks

`moi test` checks every published row and all four platform columns against the Scheme catalog. Run `moi test --suite capabilities` on a desktop host to build two release apps. The first includes optional modules and the second removes them. Both apps compare their module list, status and support flags with this table. They also [exercise the same contracts](../tests/services/contracts.moi) for displays, windows, storage, permissions, preferences and device readings. The optional build queries SQLite and enumerates controllers.

The suite checks native symbols in both builds. A compressed core probe must fit in 5 MiB on Windows or macOS, 6 MiB on Linux and 6.5 MiB on Android. These limits apply to the probe including the runtime. An app with bundled media or extra packages will have a different size.

CI runs the desktop probes and inspects the Android x86-64 binary and permissions. To run the same release checks **inside Android**, supply a dedicated [test emulator](testing.md) with `moi test --suite capabilities --target x86_64 --serial emulator-5554`. Substitute the emulator's serial and supported ABI. An absent sensor reading is a hardware observation. A missing backend is tracked as `unimplemented` in the matrix. Neither test simulates a user's permission grant or asserts that a physical device exists.

## Compatibility in 0.50.0

The public Scheme exports and [native plug-in headers](../native/include/) are unchanged from 0.49.0. No API is newly deprecated or removed. Existing apps can keep using `moi/playback`. New code can import `moi-playback` and `moi-metadata` separately to avoid linking services it does not use. Keep the existing import until both replacements are available on every required target.

The remaining implementation gaps are device haptics on Windows, sensor readings and device haptics on Linux, and sensor readings on macOS. Android media sessions remain Android-specific. A missing provider requires a different fallback from a denied permission or a temporarily disconnected device.
