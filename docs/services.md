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

## SQLite databases

The [SQLite amalgamation](https://www.sqlite.org/download.html) is pinned in the SDK. Run `moi setup` when upgrading an existing checkout. Normal builds link the engine only when they import `(moi database)`. Development builds include it for live imports.

```scheme
(import (chezscheme) (prefix (moi files) fs:) (prefix (moi database) db:))
(define files (fs:open-root "Notes"))
(define migrations
  (list
    (lambda (d) (db:execute! d "CREATE TABLE notes (id INTEGER PRIMARY KEY, title TEXT NOT NULL)"))
    (lambda (d) (db:execute! d "ALTER TABLE notes ADD COLUMN done INTEGER NOT NULL DEFAULT 0"))))
(db:with-database files "notes.db" migrations
  (lambda (d)
    (db:execute! d "INSERT INTO notes(title) VALUES (?)" "First note")
    (db:query d "SELECT id, title FROM notes WHERE done=? ORDER BY id" #f)))
```

Append one migration procedure per schema version. Opening runs the missing steps in a transaction and records progress in SQLite's `user_version`. An error rolls back the upgrade. Opening a newer database with older code raises a condition. Keep previously shipped migrations unchanged.

`with-database` closes the connection on return or error. For a long-lived connection use `open-database` with the same first three arguments, then `close!` on stop. Run `(db:transaction d thunk)` for a batch of writes. Nested calls use savepoints. An exception or nonlocal exit rolls back that scope. Let the library manage transaction boundaries.

Pass exactly one statement and bind values to `?` placeholders. `query` returns a list of row vectors. `execute!` returns SQLite's most recent change count for inserts, updates and deletes. `last-insert-id` returns the last inserted row ID. Parameters support signed 64-bit integers, finite numbers, booleans (0 or 1), UTF-8 strings, bytevectors and `db:sql-null`. Catch SQLite failures with `database-error?` and inspect `database-error-code`. The API is synchronous. Keep work on the app thread short.

Run the service tests with `-Suite database` for bound values, duplicate keys, savepoints, upgrade recovery and reopen checks.

### Typed records

Declare an immutable record and its table together. The first field is an integer or text primary key. Subsequent required fields can be `integer`, `text`, `real` (finite flonum), `blob` or `boolean`.

```scheme
(db:define-entity task "tasks" [id integer primary-key] [title text] [done boolean])
(define (create-tasks d) (db:create-table! d task-entity))
(db:with-database files "tasks.db" (list create-tasks)
  (lambda (d)
    (db:save! d task-entity (make-task 1 "Buy lemons" #f))
    (let ([row (db:find-by-id d task-entity 1)])
      (when row (display (task-title row))))
    (db:query-entities d task-entity "SELECT id, title, done FROM tasks WHERE done=?" #f)))
```

The example generates `make-task`, `task?`, field accessors and `task-entity`. Constructors check field types. `save!` inserts or updates by key. `find-by-id` returns the record or `#f`. `all` returns records ordered by key. `delete-by-id!` returns the affected row count. Select fields in declaration order when using `query-entities`. Use raw `query` for joins, nullable columns and aggregates. When changing a deployed entity, keep the old schema in the original migration and append an explicit upgrade.
