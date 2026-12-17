;; Match only reviewed versions in the SDK's own offline registry. A
;; project library named mpv or a different pin keeps its own help.
(define package-catalog
  (let ([path (path+ sdk-root "registry/registry-v1.json")])
    (if (file-regular? path)
        (vector->list (json:ref (json:parse (source-text path)) "packages"))
        '())))
(define (document-package! file versions rows)
  (for-each
    (lambda (entry)
      (let ([key (json:ref entry "name")] [version (json:ref entry "version")])
        (when (and (or (equal? file key) (starts? file (string-append key "/")))
                   (member version versions))
          (let ([cached (join (list sdk-root "build/editor-packages" (json:ref entry "sha256")) "/")])
            (document-source! (path+ cached (string-append file ".sls")) rows)))))
    package-catalog))

;; Share the documented bindings with the combined compatibility library.
(let-values ([(metadata playback)
              (partition (lambda (row) (memq (car row) '(display-name directory-entries media-tags cover-art cover-rgba)))
                         media-guides)])
  (document-package! "moi-playback" '("0.1.0" "0.2.0") playback)
  (document-package! "moi-metadata" '("0.1.0" "0.2.0") metadata))

(define (document-renamed! file versions new-versions rows)
  (document-package! file versions rows)
  (document-package! (string-append "moi-" file) new-versions rows))

(document-renamed! "mpv" '("1.0.0" "2.0.0" "2.1.0" "2.2.0") '("3.0.0" "3.1.0")
 '((player-keys! "Enable mpv keyboard input during fullscreen playback. Disable it when returning to app shortcuts."
    "No useful value." "(@ #t)")
   (player-action "Poll the next player action that the application should handle."
    "An action symbol, or #f when none is queued." "(if-let [action (@)] (handle action) model)")
   (player-level "Read the current player volume after keyboard or app changes."
    "A numeric gain level." "(@)")
   (player-rate "Read the playback speed multiplier."
    "A number. Normal speed is 1." "(@)")
   (player-muted? "Check whether player audio is muted."
    "A boolean." "(@)")
   (set-player-muted! "Mute or unmute audio while retaining the volume setting."
    "A success flag." "(@ (not (%player-muted?)))")
   (toggle-on-top! "Toggle the player window's always-on-top setting where supported."
    "No useful value." "(@)")
   (quit! "Request application exit through the native player host."
    "No useful value." "(@)")
   (pick! "Open the picker for 'playlist, 'save or 'subtitle. Read the result with playback/selection."
    "True if the picker started." "(@ 'subtitle)")
   (read-document "Read up to 4 MiB from a selected document. Use a worker for provider access."
    "A bytevector or #f on failure." "(@ path)")
   (write-document! "Write a bytevector of 1 byte to 4 MiB to a selected document."
    "True when the entire payload was written." "(@ path (string->utf8 playlist))")
   (movie-hash "Compute a movie file hash for subtitle matching. Use a worker for file access."
    "A hash string or #f on failure." "(@ movie-path)")
   (relative-document "Resolve a filename relative to another document, such as a subtitle beside a video."
    "A path or URI string, or #f when unavailable." "(@ movie-path \"episode.srt\")")
   (retain-document! "Request persistent access to a selected Android document. Windows paths need no grant."
    "A success flag." "(@ path)")
   (choose-folder! "Request Android folder access for resolving nearby files. Poll folder-result afterward."
    "True if the request started." "(@)")
   (folder-result "Poll the Android folder permission request."
    "A string such as \"ready\" or #f when no result is ready." "(@)")
   (audio-tracks "List audio tracks in the loaded media. Use the ID of an entry to switch tracks."
    "A list of (id . name) pairs." "(@)")
   (subtitle-tracks "List subtitle tracks, including external tracks loaded by the player."
    "A list of (id . name) pairs." "(@)")
   (audio-track "Read the currently selected audio track ID."
    "An integer track ID." "(@)")
   (subtitle-track "Read the currently selected subtitle track ID."
    "An integer track ID." "(@)")
   (select-audio! "Select an audio stream by the ID returned by audio-tracks."
    "A success flag." "(@ (car entry))")
   (select-subtitle! "Select a subtitle track by ID or pass -1 to turn subtitles off."
    "A success flag." "(@ -1)")
   (attach-subtitle! "Load an external subtitle file from an absolute local path."
    "A success flag." "(@ subtitle-path)")))

(document-package! "moi-icons/catalog" '("0.1.0" "0.2.0")
 '((names "Inspect the bundled icon catalog."
    "A list of icon symbols." "(memq 'heart @)")
   (path "Resolve a known icon symbol to its packaged SVG asset. Unknown names raise an error."
    "An asset path string." "(@ 'heart)")))

(document-package! "moi-icons" '("0.1.0" "0.2.0")
 '((draw "Draw an icon centered at x and y with a positive logical size and a tint color."
    "Draws into the current canvas." "(@ 'play 32 32 24 #xffffff)")
   (pulse "Draw a centered icon with a size pulse. Animate progress from 0 to 1."
    "Draws into the current canvas." "(@ 'heart 32 32 24 #xff7766 progress)")))

(document-renamed! "spectrum" '("1.0.0" "1.0.1") '("2.0.0" "2.1.0")
 '((hsv->rgb (("hue" "saturation" "value")) "Convert integer hue in degrees and integer saturation and value percentages (0–100) to RGB."
    "A packed RGB integer." "(@ 165 80 90)")))

(document-renamed! "swatches" '("1.0.0" "2.0.0") '("3.0.0" "3.1.0")
 '((ramp "Build five swatches from a hue in degrees."
    "A list of RGB integers, light to dark." "(@ 165)")
   (hex-color "Format a packed RGB color using six uppercase hexadecimal digits."
    "A string beginning with #." "(@ #x00ffaa)")
   (swatch-button "Make a selectable color sample with a stable key, RGB value, selection flag and event."
    "A button element." "(@ :mint #x33cc99 #f '(pick mint))")))

(document-package! "moi-forms" '("0.1.0" "0.2.0")
 '((trim (("text")) "Remove surrounding whitespace."
    "A string." "(@ \"  Reza  \")")
   (required "Reject empty and whitespace-only strings with a message."
    "A validation rule." "(@ \"Enter a name\")")
   (max-length (("limit" "message")) "Limit a string to a nonnegative number of characters."
    "A validation rule." "(@ 50 \"Too long\")")
   (satisfies "Apply a predicate and report a message on failure."
    "A validation rule." "(@ positive? \"Choose a positive amount\")")
   (optional "Skip a rule for blank strings."
    "A validation rule." "(@ email-rule)")
   (validate "Apply rules in order to a value."
    "The first failure message or #f." "(@ name (%required \"Enter a name\"))")
   (errors "Check a list of (key value rule ...) field descriptions."
    "An association list of failing keys and messages." "(@ fields)")
   (dirty? "Compare the initial and current data with equal?."
    "True when the data has changed." "(@ original draft)")
   (submit "Validate the fields, then call valid with no arguments or invalid with the errors."
    "The chosen callback's result." "(@ fields save show-errors)")))

(document-package! "moi-i18n" '("0.1.0" "0.2.0")
 '((language "Extract the lowercase base language of a locale string or symbol."
    "A symbol such as fa." "(@ \"fa-IR\")")
   (direction "Choose reading direction for a locale."
    "The symbol rtl for Persian, Arabic, Hebrew and Urdu, otherwise ltr." "(@ 'fa)")
   (orient "Arrange a list for a locale's reading direction."
    "The reversed list for RTL, otherwise the original list." "(@ 'fa buttons)")
   (translate "Look up a message in a catalog, falling back to English. Supply arguments for format directives."
    "The translated message. Unknown keys raise an error." "(@ messages 'en 'welcome name)")
   (plural "Choose one of two forms for an exact integer count in English or Persian."
    "The chosen value." "(@ 'en total \"item\" \"items\")")
   (number-text (("locale" "integer")) "Format an exact integer with digit grouping and locale-specific digits."
    "A display string." "(@ 'fa 1234)")))

(document-package! "moi-test" '("0.1.0" "0.2.0")
 '((mount "Create a test tree with the component laid out at a given width and height."
    "The mounted tree." "(@ page 400 800)")
   (render! "Reconcile the component into an existing test tree at the requested size."
    "The updated tree." "(@ tree page 400 800)")
   (node "Look up exactly one mounted node by key. Missing or duplicate keys raise an error."
    "The matching node." "(@ tree :save)")
   (send! (("tree" "event")) "Deliver an input event to the mounted tree."
    "The resulting message or #f." "(@ tree '(down 20 20 0))")
   (tap! "Simulate a press and release at the center of the keyed node. Optionally supply the start time."
    "The release event's result." "(@ tree :save)")
   (assert-text! "Check the name of a unique keyed node against expected text."
    "Raises on mismatch." "(@ tree :title \"Inbox\")")
   (pixel-differences "Compare two RGBA8 bytevectors using a per-channel tolerance of 0–255."
    "The number of pixels with at least one channel outside tolerance." "(@ expected actual 400 800 2)")
   (assert-screenshot! "Compare RGBA8 frames with the given dimensions and per-channel tolerance."
    "Raises on any pixel outside tolerance." "(@ expected actual 400 800 2)")))

(document-package! "moi-charts/scale" '("0.1.0-preview.1")
 '((series "Scale nonnegative finite values by their maximum and progress from 0 to 1."
    "A list of normalized heights." "(@ '(2 4 1) 1)")))

(document-package! "moi-charts" '("0.1.0-preview.1")
 '((bars "Paint nonnegative samples as bars inside layout bounds. Animate progress from 0 to 1."
    "Draws into the current canvas." "(@ samples area #x22aa99 progress)")
   (line "Draw a line through normalized samples inside layout bounds. Supply at least two values."
    "Draws into the current canvas." "(@ samples area #x22aa99 1)")
   (sparkline (("values" "area" "paint" "progress")) "Draw a compact line chart. Progress animates the sample heights from 0 to 1."
    "Draws into the current canvas." "(@ samples area #x22aa99 progress)")))

(document-package! "moi-markdown" '("0.1.0-preview.1")
 '((blocks "Split Markdown into headings, paragraphs, list items and fenced code blocks."
    "A list of (kind text) pairs." "(@ \"# Heading\")")
   (preview "Create a keyed column of styled labels from Markdown text."
    "A column element." "(@ :preview notes)")))

(document-package! "moi-channels" '("0.1.0")
 '((create "Create a bounded FIFO. With no capacity or zero, a sender and receiver must rendezvous."
    "A channel." "(@ 16)")
   (send! (("channel" "value") ("channel" "value" "timeout-ms")) "Send one value, applying backpressure when full. Use a zero timeout on the UI thread."
    "#t on acceptance, otherwise a closed, timeout or cancellation result." "(@ messages value 0)")
   (receive! (("channel") ("channel" "timeout-ms")) "Receive the next item. Zero milliseconds makes a nonblocking attempt. Never block the app thread."
    "A payload, including #f, or a closed, timeout or cancellation result." "(@ messages 0)")
   (close! "Close the channel and wake waiting tasks. Receivers can still read buffered messages."
    "No useful value. Repeated calls are safe." "(@ messages)")
   (select (("[(receive channel value) body ...]" "clauses ...")) "Wait for one distinct receive source, rotating priority. The final timeout clause is optional and uses milliseconds."
    "The selected body’s result or a cancellation result." "(@ [(receive inbox value) value] [(timeout 0) 'idle])")
   (closed? "Test whether a channel operation returned its closed result." "A boolean." "(@ result)")
   (timed-out? "Test whether a channel operation reached its timeout before committing." "A boolean." "(@ result)")
   (cancelled? "Test a channel result or scope for cancellation. With no arguments check the current task."
    "A boolean." "(@ jobs)")
   (make-scope "Create an owner for related tasks. Close the scope with shutdown! when finished."
    "A fresh task scope." "(@)")
   (with-scope (("[scope]" "body ...")) "Bind a fresh scope and cancel and join its tasks on exit. Wait for wanted results inside the body."
    "The body’s values. Task failures propagate on exit." "(@ [jobs] (run-batch jobs))")
   (spawn (("scope" "body ...")) "Start one supervised Chez thread. Channel operations in its body observe scope cancellation."
    "A task to pass to join!." "(@ jobs (index-folder folder))")
   (join! "Wait for one task outside the UI thread and rethrow its failure." "The task result." "(@ job)")
   (cancel! "Request cooperative cancellation and wake blocked senders and receivers in the scope."
    "No useful value. This does not wait for cleanup." "(@ jobs)")
   (shutdown! "Cancel and join all children from their owner and rethrow the first child failure."
    "No useful value." "(@ jobs)")
   (pipeline "Transform ordered input with one supervised task per procedure. Set a capacity for each output queue."
    "The final output channel. It closes as the pipeline drains." "(@ jobs input 8 trim normalize)")
   (bus "Create a topic broker with independent subscriber buffers." "A message bus." "(@)")
   (subscribe! "Subscribe to a topic with a positive buffer capacity. Topics compare with equal?."
    "A new channel." "(@ events 'sync 8)")
   (unsubscribe! "Detach a channel from the bus, close it and leave buffered messages available."
    "No useful value." "(@ events inbox)")
   (publish! "Offer a value to every listener on a topic without blocking. Retry if any buffer is full."
    "#t on acceptance or #f if nothing was committed due to backpressure." "(@ events 'sync 'done)")
   (on-ready! "Attach a zero-argument wake procedure that may run on a sender thread. Use listen for app events."
    "A zero-argument detach procedure." "(@ messages wake!)")))

(document-package! "moi-channels/app" '("0.1.0")
 '((listen "Turn a channel into app events using a nonblocking app-thread event constructor. An optional cleanup runs on completion, cancellation or replacement."
    "A keyed effect for moi/with-effects." "(@ 'index messages (fn [value] (list 'status value)))")))

(let ([billing
       '((session "Mount one non-consumable product in a root stack. Pass a stable key, SKU, base64 store public key and #f or a numbered request. Use a new key for another product."
           "A non-interactive Android anchor. Handle native-view events and verify tokens before granting access."
           "(@ :store \"upgrade\" public-key #f)")
         (refresh "Query ownership and localized price. Increase the positive serial across all requests to this session."
           "A request to pass to session. Inventory also refreshes on resume." "(@ 1)")
         (purchase "Request checkout in response to a user action after showing the available price. Advance the request serial."
           "A request for session. Completion arrives through native-view events." "(@ 2)"))]
      [banners
       '((banner "Place a 320 × 50 dp Android banner inline. Supply a stable key, vendor unit or zone ID and #f or a numbered request."
           "A sized view. Removing it destroys the placement." "(@ :inline unit-id #f)")
         (dock "Place a banner at the bottom of the root stack. Pass a stable key, unit or zone ID and #f or a request."
           "A dock marker that reserves space after loading. Mount only one dock." "(@ :footer unit-id #f)")
         (retry "Request a fresh banner after failure. Increase the positive serial on each user retry."
           "A request to pass to banner or dock." "(@ 1)"))])
  (document-package! "moi-myket-billing" '("0.1.0" "0.1.1" "0.1.2") billing)
  (document-package! "moi-google-billing" '("0.1.0" "0.1.1" "0.1.2")
    (cons '(acknowledge "Confirm the current purchased token only after verification and grant. Skip this when your server acknowledges purchases."
             "A numbered request for session. Success emits owned." "(@ 3 token)") billing))
  (document-package! "moi-tapsell" '("0.1.0" "0.1.1") banners)
  (document-package! "moi-google-ads" '("0.1.0" "0.1.1")
    (cons '(privacy "Request the UMP privacy options form from a user action. Show the control when the privacy event reports required."
             "A numbered request for the mounted banner or dock." "(@ 2)") banners)))

(document-package! "moi-sound" '("0.1.0")
 '((load "Preload a short WAV relative to the app assets folder. Call once on the app thread before playback."
    "A reusable clip, or #f if the audio device, file or a clip slot is unavailable." "(@ \"sounds/complete.wav\")")
   (play! "Start a voice on the app thread. Options are :volume (0–1), :pitch (0.125–8), :pan (−1 to 1), :loop, :group and :fade-in (milliseconds)."
    "A voice, or #f when paused, out of voices or the clip was unloaded." "(@ clip :volume 0.6 :pan -0.2)")
   (playing? "Check whether this particular voice is still active."
    "#t while active, #f once stopped or finished." "(@ voice)")
   (stop! "Stop one voice immediately. Other instances of the clip keep playing."
    "#t if the voice was active." "(@ voice)")
   (fade-out! "Fade one voice from its current gain and stop it. Use 0 to 60000 whole milliseconds."
    "#t if the voice was active." "(@ voice 150)")
   (unload! "Stop every instance of the clip and release the decoded samples."
    "#t if the clip was loaded." "(@ clip)")
   (group "Look up or create a group by symbol. Up to 15 named groups are available."
    "A shared group handle for use with play!, volume! and mute!." "(@ 'effects)")
   (volume! "Set a voice or group gain from 0 (silent) to 1 (full)."
    "#t if the voice or group accepted the change." "(@ effects 0.4)")
   (mute! "Mute a group without interrupting playback. Pass #f to unmute."
    "#t if the group accepted the change." "(@ effects #f)")))
