# System integration

Use [system preferences and permissions](system.md) for OS settings, browser handoff and camera access. For playback controls on the Android lock screen, use a [media session](media-session.md) so play and pause commands reach the app.

## Local notifications

Import `moi/notifications` for ordinary alerts. On Android this adds `POST_NOTIFICATIONS` to the app manifest. Music players that only need transport controls can use [media sessions](media-session.md) alone.

```scheme
(import
  moi/notifications)

(defn finished [permission]
  (when (memq permission '(granted unknown))
    (notifications/show! 7 "Export complete" "Your recording is ready.")))

;; Ask in response to a user opting in.
(notifications/request! finished)
;; Withdraw the alert when the user opens the recording.
(notifications/cancel! 7)
```

- `status` checks access without showing UI. `request!` calls back with `granted`, `denied`, `unknown`, `unavailable` or `busy`, sometimes immediately. A status of `prompt` means the app still needs authorization. After a refusal Android reports `denied` for this session until access is granted. Android 13 and later may require opening system settings after a denial. Never request again in a loop.
- `show!` accepts IDs 1–65535 and nonempty, NUL-free titles and bodies up to 120 and 4096 characters. Reuse an ID to update a notification. Results include `submitted`, `denied`, `prompt`, `busy`, `unavailable` and `failed`. Only the OS knows what the user actually saw. `cancel!` returns whether the cancellation request was accepted.
- Android uses a separate Notifications channel. macOS uses the system notification center in an app bundle. Windows uses transient shell balloons, which may shorten long messages. Linux requires a session bus and a desktop notification service. Windows and Linux return `unknown` for permission and track IDs during the current process. The desktop backends are experimental.

## Sharing text

Call `(share/text! "Trip" itinerary)` from a user action after importing `moi/share`. The title can contain up to 120 characters and the text up to 65536. Handle `opened`, `busy` and `unavailable`. The title is a hint that targets can ignore.

Android and macOS deliver `(share selected)` or `(share cancelled)` to the update function. Android can also report `(share failed)` if it cannot start the chooser. A selection only means a destination was chosen. Windows reports whether the system sheet opened and has no reliable dismissal event. Linux returns `unavailable` for the sheet.

Offer separate Copy and Email actions as fallbacks. `(share/email! "Trip" itinerary)` asks the default mail handler to open a draft. It takes a single-line subject and up to 4096 characters of text and returns a boolean. Some handlers limit URL length. The user chooses recipients and decides whether to send.

## Desktop menus

```scheme
(import
  moi/menus)

(def actions '((1 "Show library") (2 "Open file")))
(menus/install! "Music" actions)
(menus/tray! "icon.png" "My player" actions)
;; On a context click
(menus/popup! actions)
```

All three operations return a boolean. Each takes up to 64 pairs with distinct integer IDs from 1 to 65535 and nonempty labels up to 256 characters. Listen for `(menu bar id)`, `(menu context id)` and `(menu tray id)` in the update function. A dismissed popup reports `(menu context cancelled)`. Native tracking can block the caller until dismissal. Use stable IDs across replacements.

- `install!` replaces a single menu group on the primary window on Windows or the application menu on macOS. To remove it pass `'()` as the items. Linux has no portable application menu bar.
- `popup!` requires at least one item. It opens at the pointer. The experimental Linux backend loads GTK 3 on demand. A missing library or display returns false.
- `tray!` uses a PNG in the project's assets directory. Pass empty items to remove it. Tray availability and visibility depend on the desktop shell. Always keep an in-app way to access the same actions.
- Android returns false for all three. Use a visible overflow button and an in-app action sheet, offer a long press for context actions and use [media controls](media-session.md) for a background player.

For files and clipboard content, see [desktop drop events](windows.md) and [HTML with a plain-text fallback](services.md#clipboard-and-controllers).
