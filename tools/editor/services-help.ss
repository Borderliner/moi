;; Device and service APIs, keyed by their defining library.
(document! "window"
 '((primary (()) "Get the application window created by moi."
    "The integer window ID." "(@)")
   (open! "Create a resizable desktop window with a title and logical dimensions. Paint it to show the first frame."
    "A new ID, or #f on Android or failure." "(@ \"Preview\" 480 320)")
   (close! "Destroy a secondary window and its rendering resources."
    "#t on success. Primary and stale IDs return #f." "(@ preview)")
   (paint! "Clear a secondary window to the RGB background, draw with canvas operations and present its frame. Call on the UI thread, outside any other secondary paint."
    "#t if presented. The original drawing context is restored even if the procedure raises." "(@ preview #x152438 (fn [] (draw-preview)))")
   (watch-drops! "Opt in to (drop window-id kind data) events for desktop file and text drops. The kind is begin, file, text or complete."
    "#t on desktop, #f on Android." "(@ #t)")
   (watch! "Opt in to window and display changes in update. Events carry ID, kind and two integer fields. New secondary windows always deliver their own events."
    "No useful value." "(@ #t)")
   (title (("id")) "Read a window’s current title."
    "A string or #f for a stale ID." "(@ preview)")
   (title! "Request a new desktop window title."
    "A boolean indicating whether the system accepted the request." "(@ preview \"Overview\")")
   (titlebar! (("id" "height-or-#f") ("id" "height" "left" "right"))
    "Draw your own desktop title bar. The OS drags the top strip except for the left and right control widths. Use logical units. Reserve space for native macOS buttons. Pass #f to restore system decorations."
    "#t on success. Keep the system bar on #f, including Android and unsupported backends." "(@ (%primary) 56 86 144)")
   (minimum-size! "Set a desktop window’s minimum logical width and height so its controls stay reachable when resized."
    "#t if accepted, #f on Android or failure." "(@ (%primary) 390 360)")
   (state "Read current window state. Changes such as fullscreen can take effect asynchronously."
    "One of normal, minimized, maximized, fullscreen or #f for a stale ID." "(@ preview)")
   (bounds "Read the position and size in desktop window coordinates."
    "A layout bounds value or #f for a stale ID." "(@ preview)")
   (pixel-size "Read the drawable size in physical pixels at origin zero."
    "A layout bounds value or #f for a stale ID." "(@ preview)")
   (scale "Read the number of drawable pixels per logical unit."
    "A scale factor or #f for a stale ID." "(@ preview)")
   (display-id "Find the display currently hosting the window."
    "An ID for moi/display or #f if unknown." "(@ preview)")
   (visible? "Check whether a window is shown, including when covered."
    "A boolean. Stale IDs return #f." "(@ preview)")
   (focused? "Check for keyboard focus."
    "A boolean. Stale IDs return #f." "(@ preview)")
   (on-top? "Check whether the window stays above normal windows."
    "A boolean. Stale IDs return #f." "(@ preview)")
   (resize! "Request a desktop client size in logical units without recentering."
    "A boolean indicating whether the system accepted the request." "(@ preview 600 400)")
   (move! "Request a position in desktop coordinates. The window manager may restrict placement."
    "A boolean indicating whether the system accepted the request." "(@ preview 120 90)")
   (fullscreen! "Request fullscreen or return to windowed mode."
    "A boolean indicating whether the system accepted the request." "(@ preview #t)")
   (minimize! "Minimize a desktop window."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (maximize! "Maximize a resizable desktop window."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (restore! "Restore a minimized or maximized window."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (raise! "Request foreground focus on desktop."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (on-top! "Request or clear always-on-top behavior."
    "A boolean indicating whether the system accepted the request." "(@ preview #t)")
   (show! "Show a desktop window."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (hide! "Hide a desktop window without releasing its resources."
    "A boolean indicating whether the system accepted the request." "(@ preview)")
   (orientation! "Request auto, portrait or landscape for the Android activity. System policy may override the request."
    "#t when submitted on Android, #f on desktop." "(@ 'landscape)")))

(document! "display"
 '((all "Enumerate the connected displays again after a monitor change."
    "A list of display IDs." "(@)")
   (primary "Find the primary display."
    "A display ID or #f." "(@)")
   (name (("id")) "Read the system-provided monitor name."
    "A string or #f if unavailable." "(@ monitor)")
   (bounds "Read the display bounds in desktop coordinates, including negative origins."
    "A layout bounds value or #f for a stale ID." "(@ monitor)")
   (usable-bounds "Read the work area excluding system panels. Falls back to full bounds."
    "A layout bounds value or #f for a stale ID." "(@ monitor)")
   (scale "Get the display content scale. Use window/scale for actual window pixels per logical unit."
    "A positive number or #f if unavailable." "(@ monitor)")
   (orientation "Read the current hardware orientation of a display."
    "One of landscape, portrait, landscape-flipped, portrait-flipped, unknown or #f after disconnect." "(@ monitor)")
   (refresh-rate "Read the current display mode’s nominal refresh rate."
    "Hertz or #f when unknown." "(@ monitor)")))

(document! "media-session"
 '((available? "Check whether Android media controls are linked in this build."
    "A boolean. Desktop hosts return #f." "(@)")
   (acquire! "Request Android audio focus immediately before starting playback. Respect a denied request."
    "#t if focus was granted." "(@)")
   (publish! "Publish a key, title, artist, album, duration and position in seconds and a rate. Use 0 for pause. Incoming controls arrive as (media command seconds)."
    "#t when accepted. A positive rate starts a foreground playback service." "(@ id title artist album duration position 1)")
   (artwork! "Publish square RGBA8 artwork for the current track. The side must be 1 through 1024 pixels."
    "#t when accepted." "(@ 160 pixels)")
   (background! "Move the Android playback task to the background while preserving its session."
    "#t when the request was submitted." "(@)")
   (end! "Remove media controls, stop the foreground service and abandon audio focus. Stop your decoder separately."
    "#t when supported." "(@)")))

(document! "system"
 '((platform "Identify the target running this app." "windows, android, linux or macos, or #f outside a moi host." "(@)")
   (capabilities "List all known capability names, including unimplemented ones." "A fresh list of symbols for capability-status or supports?." "(@)")
   (capability-status "Look up a capability on the current or named target, independent of imports and connected hardware." "supported, experimental, unavailable or unimplemented. Unknown names raise an error." "(@ 'http 'macos)")
   (linked-modules "Inspect optional native modules compiled into this app, excluding core services and package names." "A fresh list of module symbols, empty outside a moi host." "(@)")
   (supports? "Check whether the app includes a supported or experimental implementation. This does not check hardware or grant permissions." "#t if implemented and linked, otherwise #f. Unknown names raise an error." "(@ 'haptics)")))

(document! "system"
 '((appearance "Read the preferred application color scheme on the app thread."
    "The symbol light, dark or unknown if no preference is available." "(@)")
   (reduced-motion? "Check whether the system asks apps to limit motion. The default view runtime also honors this setting."
    "A boolean. Defaults to #f when unavailable." "(@)")
   (high-contrast? "Check whether the user requests stronger contrast. Prefer solid surfaces and clear outlines."
    "A boolean. Defaults to #f when unavailable." "(@)")
   (reduced-transparency? "Check whether the OS requests opaque surfaces. Standard glass surfaces also honor high contrast."
    "A boolean. Defaults to #f when unavailable." "(@)")
   (text-scale "Get the preferred text size multiplier. Apply it when choosing font sizes, separately from display density."
    "A positive number, defaulting to 1.0." "(* 16 (@))")
   (locales "Read system language preferences in order, with regions when available."
    "A list of strings like en-GB, empty when unknown." "(@)")
   (locale "Read the first preferred language tag."
    "A string such as fa-IR or und when unknown." "(@)")
   (watch! "Enable or stop (system-changed) events for appearance, accessibility and locale changes. Read fresh values in the handler."
    "Unspecified. Watching starts disabled." "(@ #t)")
   (web-url? "Check the browser handoff syntax. Accept absolute percent-encoded HTTP or HTTPS web addresses with a DNS name or IPv4 address."
    "A boolean. The host may still be unreachable." "(@ \"https://example.org/help\")")
   (keep-awake! (("owner" "enabled?"))
    "Request foreground display wakefulness from the app thread. Use a stable symbol, fixnum or nonempty string. Release the same owner with #f. Repeated calls are idempotent and other owners stay active."
    "#t when accepted, #f if unavailable or rejected." "(@ :reader #t)")
   (open-url! "Ask the OS to open an HTTP or HTTPS link after a user action. Invalid links and unsupported schemes are rejected."
    "#t if the system accepted the handoff, otherwise #f." "(@ \"https://example.org/help\")")))

(document! "permissions"
 '((status "Check camera access without prompting. Import moi/camera to include the platform declarations."
    "One of 'granted, 'denied, 'prompt, 'busy or 'unavailable. On Android 'denied includes access never requested." "(@ 'camera)")
   (request! "Request camera permission on the application thread. The callback can run immediately when busy or unavailable."
    "The callback receives 'granted, 'denied, 'busy or 'unavailable." "(@ 'camera handle-access)")
   (request "Create an effect for moi/with-effects. It sends a (permission camera result) event, including for unavailable platforms."
    "An effect. The result is 'granted, 'denied, 'busy or 'unavailable." "(@ 'camera)")
   (pending? "Check whether a permission callback is awaiting delivery, including an explicit Android request."
    "A boolean. The camera's own prompt is tracked separately by status." "(@)")))

(document! "private/permissions"
 '((request-permission "Request a manifest permission by its Android string name. The callback receives `granted`, `denied`, `busy` or `unavailable` and may run immediately."
    "The result arrives through the callback." "(@ \"android.permission.CAMERA\" handle-permission)")))

(document! "private/workers"
 '((flush (("key" "seconds")) "Wait for the latest job with this key during stop. Use a positive budget up to 30 seconds. Flush each required key separately. Waiting preserves other keys’ results and starts only the requested job and its lane predecessors. A missing job is already finished. Failure and timeout reach the app error handler. Work must cooperate with cancellation."
    "A shutdown effect. Put it after the final write in moi/with-effects." "(on (stop) => (moi/with-effects state (save state) (@ :save 2)))")
   (watch (("key" "start")) "Subscribe to a source without occupying a worker. Setup receives a thread-safe wake procedure and returns two values, a nonblocking poll and cleanup. Polling pauses during suspension. Under queue pressure, subscriptions and workers take turns with the available slots. Poll on the app thread returns an event, #f while idle or an EOF object to finish. Replacing or cancelling the key disposes the source. During shutdown, every cleanup runs even if one fails."
    "An effect to return with the model." "(@ 'inbox (fn [wake!] (values next-event! (attach! wake!))))")
   (perform "Run `work` with a progress reporter and a cancellation predicate on a worker thread. The optional timeout is in seconds. Use a shared lane to serialize work."
    "An effect for `moi/with-effects`. Handle `(worker key status value)` in your update function." "(@ 'scan (fn [report cancelled?] (scan report cancelled?)) 10)")
   (cancel "Detach a subscription or request cancellation of background work with this key. Workers can poll their cancellation predicate to stop early."
    "An effect for `moi/with-effects`." "(@ 'scan)")))

(document! "async"
 '((perform-when (("enabled?" "[key]" "[report cancelled?]" "body ...") ("enabled?" "[key timeout]" "[report cancelled?]" "body ...") ("enabled?" "[key timeout lane]" "[report cancelled?]" "body ...")) "Start a worker when the condition is true, or cancel the key when false. Bind two names for reporting progress and checking cancellation. Timeout is in seconds."
    "An effect to return with the model." "(@ path ['cover 10] [report cancelled?]\n  (playback/cover-rgba path 128))")))

(define media-guides
 '((load-asset! "Load bundled media by a relative asset name. Use forward slashes and omit a leading slash."
    "A boolean indicating whether the player accepted the request. Check `status` for progress." "(@ \"audio/intro.ogg\")")
   (load-file! "Load a filesystem path or a selected Android content URI. Decoding can finish later."
    "A boolean indicating whether the request was accepted." "(@ (car paths))")
   (play! "Start or resume the current media."
    "A boolean indicating whether playback was requested successfully." "(@)")
   (pause! "Pause the current media at its playhead."
    "A boolean indicating whether the request succeeded." "(@)")
   (close! "Leave fullscreen and release the current media."
    "No useful value." "(@)")
   (seek! "Seek to an absolute position in seconds, from 0 to 2147483. For drag previews, send the final position on release."
    "A boolean indicating whether the seek was accepted." "(@ (+ (%position) 10))")
   (volume! "Set the player volume from 0 (silent) to 1 (full)."
    "A success flag." "(@ 0.75)")
   (speed! "Set the playback multiplier from 0.5 to 2. Use 1 for normal speed."
    "A success flag." "(@ 1.25)")
   (position "Read the current playhead in seconds."
    "A nonnegative number." "(def elapsed (@))")
   (duration "Read the length of the current media in seconds."
    "A nonnegative number, or zero when unknown." "(def total (@))")
   (status "Check the current state of the media player."
    "One of `empty`, `loading`, `paused`, `playing`, `ended` or `failed`." "(eq? (@) 'playing)")
   (video-size "Read the source dimensions before fitting the video into its display area."
    "Layout bounds at the origin. Check for positive width and height." "(layout/width (@))")
   (video! "Show the video centered in absolute viewport bounds, preserving its aspect ratio."
    "A boolean. Returns `#f` when there is no video size or the draw failed." "(@ (layout/bounds 0 0 640 360))")
   (hide-video! "Hide the video surface while keeping the player loaded."
    "No useful value." "(@)")
   (fullscreen! "Request fullscreen with `#t` or restore the window with `#f`."
    "A success flag." "(@ #t)")
   (brightness! "Set playback brightness using a level from 0 to 1."
    "No useful value." "(@ 0.8)")
   (choose! "Open the platform media picker. Poll `selection` for the result."
    "A boolean indicating whether the picker started." "(@)")
   (selection "Collect the result of the file picker once it is ready."
    "A list of paths or content URIs, an empty list on cancellation, or `#f` while waiting." "(if-let [paths (@)] (append queue paths) queue)")
   (display-name "Read the last path component or ask the Android document provider for a display name."
    "A string, or `#f` if unavailable." "(@ path)")
   (cover-art "Decode embedded artwork into a square bitmap. The side length must be 1 to 1024 pixels."
    "A canvas bitmap, or `#f` if no artwork could be read." "(@ path 256)")
   (document-provider? "Check whether folder selection uses document grants instead of filesystem paths."
    "True on Android, false on Windows and Linux." "(@)")
   (choose-directory! "Open a folder picker. Use `directory-selection` to collect the result."
    "A boolean indicating whether the picker started." "(@)")
   (directory-selection "Collect the result of the folder picker."
    "A list with the selected path or tree URI, an empty list on cancellation, or `#f` while waiting." "(def folders (@))")
   (directory-entries "List one folder level. Pass `'versioned` to include a change token for incremental indexing. Run expensive scans on a worker."
    "A list of `(directory? path name)` rows, or `#f` on failure. Versioned rows add a string or `#f`." "(@ folder 'versioned)")
   (media-tags "Read the title, artist, album and duration from a file or content URI."
    "A `(title artist album seconds)` list, or `#f`. Unknown duration is zero." "(@ path)")
   (cover-rgba "Decode embedded cover art to raw square RGBA pixels. The integer side length must be 1 to 1024."
    "A bytevector with four bytes per pixel, or `#f` if unavailable." "(@ path 120)")))

(document! "playback" media-guides)

(document! "files"
 '((open-root "Open or create the application's data directory. Use a stable simple application name."
    "A root handle for relative file operations." "(def root (@ \"Sona\"))")
   (root? (("value")) "Test for a file root returned by `open-root`."
    "A boolean." "(@ root)")
   (resolve "Resolve a relative name inside a root. Use forward slashes. Parent traversal, symbolic links and invalid components raise an error."
    "A native path string. The file need not exist." "(@ root \"lists/favorites.m3u\")")
   (exists? "Check whether a file or directory exists under the application root."
    "A boolean." "(@ root \"library.db\")")
   (directory? "Check whether a relative name identifies a directory."
    "A boolean." "(@ root \"cache\")")
   (entries "List immediate entries in the root or a named subdirectory."
    "A sorted list of name strings." "(@ root \"cache\")")
   (create-directory! "Create a directory at a relative path under the root. Create its parent first."
    "No useful value. Raises on failure." "(@ root \"cache\")")
   (remove-directory! "Remove an empty directory from the application root."
    "No useful value. Raises on failure." "(@ root \"old-cache\")")
   (remove-file! "Delete a regular file under the root. Missing files and directories raise an error."
    "No useful value." "(@ root \"preview.tmp\")")
   (move! "Move a regular file within the same root, replacing the destination file if present."
    "No useful value. Raises on failure." "(@ root \"draft.txt\" \"note.txt\")")
   (read-bytes "Read a whole file relative to the application root."
    "A bytevector containing the file contents." "(@ root \"cover.png\")")
   (read-text "Read a file under the application root as UTF-8."
    "A string." "(@ root \"notes.txt\")")
   (write-bytes! "Write a bytevector to a temporary file beside the destination, then replace the destination."
    "No useful value. Raises on failure." "(@ root \"cover.png\" bytes)")
   (write-text! "Encode a string as UTF-8 and replace the destination via a temporary file."
    "No useful value. Raises on failure." "(@ root \"notes.txt\" \"Hello\")")))

(document! "storage"
 '((preferences-directory "Get writable application storage using a name containing letters, digits, hyphens or underscores."
    "A directory path string." "(@ \"Sona\")")))

(document! "clipboard"
 '((read-text "Read UTF-8 text from the system clipboard."
    "A string, or `#f` if unavailable." "(or (@) \"\")")
   (write-text! "Copy a string without NUL characters to the system clipboard."
    "A success flag." "(@ title)")
   (read-html "Read the clipboard HTML fragment without interpreting it. Treat external markup as untrusted."
    "A string, or #f if HTML is unavailable." "(@)")
   (write-html! "Publish an HTML fragment and a plain-text fallback together."
    "A boolean indicating success." "(@ \"<b>moi</b>\" \"moi\")")
   (clear! "Clear the system clipboard."
    "A success flag." "(@)")))

(document! "camera"
 '((devices "Enumerate cameras before choosing one to open."
    "A list of camera descriptors, possibly empty." "(@)")
   (device? (("value")) "Check whether a value is a camera descriptor."
    "A boolean." "(@ camera)")
   (device-id (("device")) "Read the runtime ID of an enumerated camera."
    "An integer." "(@ device)")
   (device-name (("device")) "Read the camera name for a picker or settings page."
    "A display string." "(@ device)")
   (device-position (("device")) "Check which way a camera faces."
    "The symbol `front`, `back` or `unknown`." "(eq? (@ device) 'front)")
   (open! (("device") ("device" "width" "height")) "Request a camera preview at 640 × 480 or a chosen width and height in pixels (1–4096). Poll `status` if permission is pending."
    "A state symbol such as `pending`, `ready` or `denied`." "(@ device 1280 720)")
   (status "Check the state of the active camera."
    "One of `closed`, `pending`, `ready`, `denied`, `disconnected`, `unavailable` or `busy`." "(eq? (@) 'ready)")
   (update! "Try to acquire the next preview frame before drawing or saving."
    "True when a new frame was received." "(when (@) (draw-preview))")
   (close! (()) "Stop the active camera and release its resources."
    "No useful value." "(@)")
   (width (()) "Read the camera frame width."
    "An integer in pixels." "(@)")
   (height (()) "Read the camera frame height."
    "An integer in pixels." "(@)")
   (png "Encode the current camera frame as PNG. Raises if there is no frame or encoding fails."
    "A bytevector." "(def photo (@))")
   (save! "Save the current PNG to a relative filename in a `files/open-root` directory."
    "No useful value. Raises on failure." "(@ root \"photo.png\")")))

(document! "gamepad"
 '((devices "Enumerate the connected gamepads."
    "A list of gamepad descriptors." "(@)")
   (device? (("value")) "Test whether a value is a gamepad descriptor."
    "A boolean." "(@ pad)")
   (device-id (("device")) "Read the runtime identifier of a gamepad."
    "An integer." "(@ pad)")
   (device-name (("device")) "Get the controller's name for display."
    "A string." "(@ pad)")
   (open! "Open a gamepad descriptor before reading its inputs."
    "True on success." "(@ pad)")
   (connected? "Check whether a gamepad is still connected."
    "A boolean." "(@ pad)")
   (close! "Release the gamepad handle when finished."
    "No useful value." "(@ pad)")
   (pressed? "Check a button by symbol, such as `south`, `up`, `start` or `left-shoulder`."
    "True while the button is down." "(@ pad 'south)")
   (axis "Read `left-x`, `left-y`, `right-x`, `right-y`, `left-trigger` or `right-trigger`."
    "A numeric axis value." "(@ pad 'left-x)")
   (rumble! "Set low and high motor strength independently from 0 to 1 for an integer number of milliseconds."
    "A success flag." "(@ pad 0.2 0.6 100)")))

(document! "private/diagnostics"
 '((release-info "Inspect the project release metadata without calling a procedure."
    "An association list with `id`, `version` and `target` string values, or `#f` during development." "(and @ (assq 'version @))")
   (last-failure "Read the last uncaught Scheme callback failure saved by a release build."
    "An error detail string or `#f` when unavailable." "(or (@) \"No error recorded\")")
   (clear-failure! "Remove the stored callback failure after handling it."
    "No useful value." "(@)")))

(document! "fields"
 '((field-ref "Read a non-opaque record field by symbol. The optional location adds context to errors. Prefer `task.title` for a known field."
    "The field value. Unknown names raise an error." "(@ task 'title)")))

(document! "text"
 '((grapheme-breaks "Find the boundaries between user-perceived characters, including combining marks and emoji sequences."
    "A list of string indices from zero through the string length." "(@ \"👋🏽!\")")
   (grapheme-count "Count extended grapheme clusters in a string."
    "A nonnegative integer." "(@ \"👋🏽\")  ; 1")
   (previous-grapheme "Move left by one grapheme boundary from a string index."
    "The preceding index, clamped to zero." "(@ title (string-length title))")
   (next-grapheme "Move right by one grapheme boundary from a string index."
    "The next index, clamped to the string length." "(@ title 0)")
   (text-direction "Find the direction of the first strongly directional character."
    "The symbol `ltr`, `rtl` or `neutral`." "(@ \"سلام\")")))

(document! "json"
 '((parse "Decode a JSON string. Arrays become vectors, objects keep string keys and JSON null becomes `null-value`."
    "A decoded value. Invalid input raises an error." "(@ \"[1,true,null]\")")
   (stringify "Encode a supported JSON value. Use vectors for arrays and `object` for objects."
    "A JSON string." "(@ (%object (cons \"count\" 3)))")
   (null-value "Use this constant to distinguish JSON null from the boolean `#f`."
    "The symbol `null`." "(eq? value @)")
   (object "Build a JSON object from pairs with unique string keys."
    "A JSON object." "(@ (cons \"title\" title) (cons \"done\" #f))")
   (object? (("value")) "Test for a JSON object."
    "A boolean." "(@ value)")
   (members "Read all members of an object as key/value pairs."
    "A copied association list with string keys." "(@ obj)")
   (ref "Look up a string key. Supply a fallback to distinguish missing keys from stored false values."
    "The member value, the fallback if absent, or `#f` by default." "(@ obj \"title\" \"Untitled\")")))

(document! "http"
 '((request "Schedule an HTTP worker keyed for cancellation. Pass a method string, URL and optionally headers, body, timeout in seconds and byte limit."
    "An effect. A successful worker emits `(worker key done response)`. Check the HTTP status separately." "(@ 'feed \"GET\" url)")
   (fetch "Perform an HTTP request synchronously on a worker. Optional arguments are header pairs, data, timeout in seconds (15) and a maximum response size (4 MiB)."
    "A response object. Transport failures raise an error." "(@ \"GET\" url '() #f 10)")
   (response? (("value")) "Test whether a value is an HTTP response."
    "A boolean." "(@ value)")
   (status (("response")) "Read the HTTP status code, including error responses."
    "An integer status code." "(= (@ res) 200)")
   (headers (("response")) "Read all response headers."
    "An association list of name and value strings." "(@ res)")
   (header "Find the first response header matching a name, ignoring case."
    "A string or `#f` if absent." "(@ res \"Content-Type\")")
   (body (("response")) "Read the raw HTTP response payload."
    "A bytevector." "(@ res)")
   (text "Decode the response body as UTF-8."
    "A string." "(json/parse (@ res))")))

(document! "websocket"
 '((perform "Run a WebSocket worker with `send!`, `receive!`, `report` and `cancelled?`. Optional arguments are headers, timeout in seconds and message byte limit."
    "A keyed effect. Worker events deliver progress and the result." "(@ 'feed url (fn [send! receive! report cancelled?] (receive!)))")
   (call-with-websocket "Connect on a worker and call `work` with `send!` and `receive!` for the duration of the connection. Receive yields text, bytes or EOF."
    "The worker callback's result. The socket closes on exit." "(@ url (fn [send! receive!] (send! \"hello\") (receive!)))")))

(document! "private/sqlite"
 '((open-database "Open SQLite beneath a file root. Supply ordered migration procedures taking `db`. Missing migrations run in a transaction."
    "An open database handle. Call `close!` when finished." "(@ root \"notes.db\" migrations)")
   (database? (("value")) "Test whether a value is a database handle."
    "A boolean." "(@ db)")
   (close! "Close the connection on its owning thread."
    "No useful value." "(@ db)")
   (with-database "Open a database, run pending migrations and pass the handle to a procedure. Close it even on failure."
    "The values returned by the procedure." "(@ root \"notes.db\" migrations (fn [db] (%schema-version db)))")
   (transaction "Run a zero-argument procedure in a transaction. Commit on normal return and roll back on failure. Nested calls use savepoints."
    "The values returned by the procedure." "(@ db (fn [] (save-notes db)))")
   (execute! "Run one SQL statement without result rows. Supply a bound value for each `?`. Use `query` to read rows."
    "SQLite's change count for the connection." "(@ db \"UPDATE notes SET title=? WHERE id=?\" title id)")
   (query "Run one statement that returns rows. Bind arguments to the placeholders in order."
    "A list of row vectors in result order." "(@ db \"SELECT title FROM notes WHERE id=?\" id)")
   (sql-null "Bind SQL NULL with this constant and use it to identify NULL columns."
    "The symbol `sql-null`." "(eq? (vector-ref row 0) @)")
   (last-insert-id "Read the row ID of the last successful insert on this connection."
    "An integer." "(@ db)")
   (schema-version "Read SQLite's `user_version`, used to track migrations."
    "An integer migration version." "(@ db)")
   (database-error? (("condition")) "Check whether a raised condition includes an SQLite failure."
    "A boolean." "(@ condition)")
   (database-error-code (("condition")) "Extract the numeric error code from a database error condition."
    "An SQLite error code." "(@ condition)")))

(document! "database"
 '((perform "Run a worker with `db`, `report` and `cancelled?`. Jobs for the same root and file run in order. The optional timeout is in seconds."
    "A keyed effect that opens and closes its database on the worker thread." "(@ 'load root \"notes.db\" migrations\n  (fn [db report cancelled?] (%all db note-entity)))")
   (define-entity (("name" "table" "[key type primary-key]" "[field type] ...")) "Declare a typed SQLite record. Use an integer or text primary key and integer, real, text, boolean or blob fields."
    "A constructor, predicate, accessors and a table descriptor such as `note-entity`." "(@ note \"notes\" [id integer primary-key] [title text])")
   (create-table! "Create a strict table for a descriptor from `define-entity`. Call once in a migration."
    "SQLite's change count after the statement." "(@ db note-entity)")
   (save! "Insert an entity or update its fields on a primary key conflict."
    "The number of rows changed." "(@ db note-entity (make-note 1 \"Draft\"))")
   (find-by-id "Look up an entity by its primary key."
    "The matching record or `#f`." "(@ db note-entity 1)")
   (all "Read all records for an entity descriptor, ordered by primary key."
    "A list of records." "(@ db note-entity)")
   (delete-by-id! "Delete a record by its primary key."
    "The number of rows removed." "(@ db note-entity 1)")
   (query-entities "Run a parameterized query whose columns follow the entity's declared field order."
    "A list of typed records." "(@ db note-entity \"SELECT id, title FROM notes WHERE id > ?\" 5)")))

(document! "documents"
 '((open! "Request files on the UI thread. Supply extensions without dots and an optional multiple-selection flag. Poll `%selection` for completion."
    "#t if started or #f if busy or unavailable." "(@ '(\"txt\" \"md\") #t)")
   (save! "Ask where to save a file. Suggest a name without a path. Poll `%selection` before writing."
    "#t if the dialog started." "(@ \"Note.txt\")")
   (folder! "Ask for a directory. Poll `%selection` to get its handle."
    "#t if the dialog started." "(@)")
   (selection "Consume the active dialog result once. Poll on a timer while pending."
    "A list of handles, 'cancelled, 'denied, 'failed or #f while pending or idle." "(@)")
   (standard-directory "Look up home, desktop, documents, downloads, music, pictures or videos. Android returns app-specific directories."
    "A folder handle or #f if unavailable." "(@ 'documents)")
   (from-path "Wrap a trusted absolute path or Android content URI. Set the second argument to #t for folders. This does not grant access."
    "A document handle." "(@ path #t)")
   (document? (("value")) "Test for a file or folder handle."
    "A boolean." "(@ item)")
   (locator (("doc")) "Get the original path or Android content URI for storage or interoperation."
    "A string." "(@ item)")
   (folder? (("doc")) "Check the declared kind without touching the filesystem."
    "#t for folders, #f for files." "(@ item)")
   (name "Look up the file or folder display name. Android providers can block."
    "A string or #f if unavailable." "(@ item)")
   (children "List a directory or Android document tree one level deep. Use a worker for slow providers."
    "A list of handles, possibly empty, or #f on failure." "(@ folder)")
   (read-bytes "Read a complete file within a limit in bytes. Defaults to 16 MiB and accepts up to 64 MiB."
    "A bytevector or #f for an inaccessible or oversized file." "(@ item 4096)")
   (read-text "Read a UTF-8 document up to 16 MiB. Use a worker for slow providers."
    "A string or #f on failure." "(@ item)")
   (write-bytes! "Replace a file with up to 64 MiB. A failed write may truncate the file."
    "#t on success, #f otherwise." "(@ item #vu8(1 2 3))")
   (write-text! "Replace a file with UTF-8 text up to 64 MiB. A failed write may truncate the file."
    "#t on success, #f otherwise." "(@ item \"Notes\")")
   (retain! "Persist an Android picker grant. Choose read (default), write or read-write. Only request granted modes."
    "#t if retained, #f if unsupported or denied." "(@ item 'read)")
   (persisted? "Check persisted Android URI access for read (default), write or read-write. Files may still become unavailable."
    "A boolean, always #f for local paths." "(@ item 'read)")
   (release! "Give up persisted Android access for read (default), write or read-write. The document remains intact."
    "#t if released, #f if unsupported or denied." "(@ item 'read)")))

(document! "notifications"
 '((status "Check system notification access without prompting. A prompt may still require a trip to system settings after denial."
    "Returns granted, prompt, denied, busy, unknown or unavailable." "(@)")
   (request! "Ask the system for notification permission. The callback receives a status symbol and can run immediately."
    "Returns an unspecified value. Handle denied and unavailable without retry loops." "(@ handle-access)")
   (show! "Submit or replace a local notification. Use an integer ID from 1 to 65535, a title up to 120 characters and a body up to 4096. Check permission first."
    "Returns submitted, denied, prompt, busy, unavailable or failed. The OS decides whether to display it." "(@ 7 \"Export\" \"Your file is ready\")")
   (cancel! "Ask the system to withdraw a notification by its integer ID."
    "Returns true if the system accepted the cancellation." "(@ 7)")))

(document! "share"
 '((text! "Open the system share sheet with a title and plain text. Android and macOS report selection or cancellation in a share event."
    "Returns opened, busy or unavailable. Opening a sheet does not confirm delivery." "(@ \"Notes\" \"Meet at six\")")
   (email! "Open a draft in the default email client with a single-line subject and a body. The user chooses recipients and sends it."
    "Returns true if the system accepted the draft URL." "(@ \"Schedule\" \"Meet at six\")")))

(document! "menus"
 '((install! "Install a named menu on the primary window with up to 64 (id label) pairs. Use distinct integer IDs from 1 to 65535. Pass an empty list to remove the group."
    "Returns a boolean. Selections produce (menu bar id)." "(@ \"File\" '((1 \"Open\") (2 \"Save\")))")
   (popup! "Show a context menu at the pointer using nonempty (id label) pairs."
    "Returns a boolean. Expect (menu context id) or (menu context cancelled) after opening." "(@ '((1 \"Copy\") (2 \"Paste\")))")
   (tray! "Show a tray icon from a packaged PNG asset with a tooltip and (id label) pairs. Empty items remove it."
    "Returns a boolean. Selections produce (menu tray id)." "(@ \"icon.png\" \"Notes\" '((1 \"Show\")))")))
