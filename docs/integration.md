# System integration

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
