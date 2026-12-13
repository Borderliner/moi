# Native services

## App files

```scheme
(import (chezscheme) (prefix (moi files) fs:))
(define files (fs:open-root "Notes"))
(unless (fs:exists? files "drafts") (fs:create-directory! files "drafts"))
(fs:write-text! files "drafts/first.txt" "Hello, moi!")
(fs:read-text files "drafts/first.txt")
(fs:entries files "drafts")
```

`open-root` creates a data directory under the SDL preferences directory. Use a simple, stable application name. Windows stores preferences under the user's roaming application data. Android uses the installed app's private files. Files survive app restarts. Clearing app data or uninstalling the Android app removes them.

Use UTF-8 strings with `read-text` and `write-text!`, or bytevectors with `read-bytes` and `write-bytes!`. Both writers close a new file beside the destination, then replace it with a single rename. A failed write keeps the previous file. This does not guarantee persistence through a power loss. `move!` also replaces an existing destination file.

Paths are relative to the root and use forward slashes. `resolve` returns the OS path for interoperability. Absolute paths, empty components, parent traversal, device names and existing symbolic links below the root are rejected. This interface is for trusted application data. It cannot protect against another process replacing paths during a file operation. Operations are synchronous. For very large files use Chez ports with `resolve`.

Use `entries` on a root or a named directory for a sorted list, and `exists?` and `directory?` to check paths. `create-directory!` creates one level. `remove-file!` deletes a regular file. `remove-directory!` requires an empty directory. I/O failures raise Scheme conditions.

Run `pwsh -File tests/native-services.ps1 -Suite files -Target windows` or substitute `-Target x86_64 -Serial DEVICE_ID` for the emulator. Tests use an isolated application and cover failed replacements, Unicode, binary data and invalid paths.
