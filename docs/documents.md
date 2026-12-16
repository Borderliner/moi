# Documents and system dialogs

For example, a player can use the document picker to choose a playlist. Keep the returned reference with the app data and provide a way to select it again if access expires. For app-owned files, see [storage and databases](services.md).

Import `moi/documents` to work with files the user chooses. Use [moi/files](services.md#app-files) for data inside an app-owned root. Neither library requires a playback provider or broad Android storage permissions.

[Tally](../examples/tally/main.moi) counts words or folder entries and saves a report. [Sona](../examples/sona/sona/app.moi) uses multiple selection, persistent folder access and playlist export.

## Ask, then collect one result

Start a dialog on the app thread. Only one request can be outstanding, including a result waiting to be collected. The commands return `#t` when accepted and `#f` when busy or unavailable.

```scheme
(import
  moi
  moi/documents)

;; Start one of these from an event handler.
(documents/open! '("txt" "md") #t)
(documents/save! "Notes.txt")
(documents/folder!)
```

`open!` defaults to any file and a single selection. Extensions are hints, supplied without dots. The system can show other files, especially when an Android provider has no MIME mapping. Validate the content before using it. `save!` takes a suggested filename. A provider can create a new empty document immediately upon confirmation.

After a successful request, poll `(documents/selection)` on a timer such as `(moi/every 'picker .15)`. Stop the timer with `(moi/cancel 'picker)` after the first non-false result.

| Result | Meaning |
| --- | --- |
| `#f` | Pending, idle or already collected |
| List of handles | One or more files, or a single folder |
| `'cancelled` | User dismissed the dialog |
| `'denied` | The system refused access |
| `'failed` | Backend unavailable or invalid response |

Android can reclaim the app while its picker is open. Check for an uncollected result on startup. Save the intended operation and any unsaved data before launching a dialog if the operation must survive process death. Never write an empty replacement when that state has been lost.

## Use a handle

- `document?` recognizes a handle and `folder?` reports its declared kind. `name` returns the display name or `#f`. `children` lists one level as handles, including an empty list for an empty folder. It returns `#f` on failure.
- `locator` returns an absolute path or a `content://` URI. Recreate a handle with `(documents/from-path locator folder?)`. The folder flag defaults to `#f`. Wrapping a path neither verifies its existence nor grants access. Treat provider URIs as opaque values. Only restore trusted locators.
- `standard-directory` takes one of `'home`, `'desktop`, `'documents`, `'downloads`, `'music`, `'pictures` or `'videos`. It returns a folder handle or `#f`. Desktop names depend on the OS. Android home is internal app storage, desktop is unavailable and the others are app-specific external directories.
- `read-text` reads UTF-8. `read-bytes` accepts an optional byte limit. Both default to 16 MiB. An oversized or inaccessible file returns `#f`. `write-text!` and `write-bytes!` replace the contents and return a boolean. Reads and writes are capped at 64 MiB. A failed write may leave a truncated file. Dialog responses and Android listings allow 4 MiB of encoded locators.

Run blocking operations such as reading, writing and listing a cloud folder in a [worker](services.md). Keep handles on the app side and pass a locator to the worker if its input must be serializable.

## Keep access on Android

```scheme
(when (documents/retain! folder 'read)
  (remember-folder (documents/locator folder)))

;; After a restart
(def folder (documents/from-path saved-locator #t))
(when (documents/persisted? folder)
  (documents/children folder))

;; When the app no longer needs the grant
(documents/release! folder)
```

The optional mode is `'read` by default, or `'write` or `'read-write`. Retain the selected tree root for future access to children. These calls return `#f` for ordinary paths or unsupported grants. A provider can revoke access or delete a document at any time. Check each operation even if the permission was retained. Releasing a grant leaves the document in place.
