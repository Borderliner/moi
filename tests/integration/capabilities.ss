;; Rebuild the same release with and without optional services. Check both
;; the executable itself and the public API from within the compiled app.
(load "tests/probe-release.ss")
(define os (if mobile? "android" host))
;; Use the published table as an independent expectation for the release
;; runtime. The host test also checks all four columns against the catalog.
(define column (case (string->symbol os) [(windows) 3] [(android) 4] [(linux) 5] [(macos) 6]))
(define rows
  (map (lambda (line)
         (let ([cells (map trim (split line "|"))])
           (expect (length cells) => 8)
           (map string->symbol (list (replace (cadr cells) "`" "") (caddr cells) (list-ref cells column)))))
       (filter (lambda (s) (starts? s "| `")) (lines "docs/capabilities.md"))))
(copy "tests/services/contracts.moi" (path app "probe/contracts.moi"))
(define (source optional?)
  (define modules (if optional? (append '(gamepad database)
    (cond [mac? '(camera)] [mobile? '(session)] [else '()])) '()))
  (format "(import
  (open moi/test)
  moi
  moi/container
  probe/contracts~a)

(contracts/check-platform '~a '~s '~s)
~a~a
(moi/log-line \"PASS native capabilities ~a ~s\")
(container/run 0 (fn [model event] model) (fn [model] (container/label :title \"Probe\")))
" (if optional? (cat "\n  moi/files\n  moi/gamepad\n  moi/database"
      (cond [mac? "\n  moi/camera"] [mobile? "\n  moi/media-session"] [else ""])) "")
  os modules rows
  (if optional?
    "(expect (list? (gamepad/devices)))
(let ([root (files/open-root \"moi-contract-test\")]
      [file (format \"probe-~x-~x.db\" (get-process-id) (random 999999))])
  (database/with-database root file '()
    (fn [db] (expect (database/query db \"SELECT ?\" 42) => (list (vector 42)))))
  (files/remove-file! root file))" "")
  (if (and mobile? optional?)
      "\n(expect (media-session/available?))\n(expect (media-session/end!))\n(expect (media-session/end!))" "")
  os optional?))

(define (inspect data optional?)
  (let ([s (utf8->string data)])
    (ensure (find-at s "moi_system_info") "Missing capability binding")
    (for-each (lambda (name)
      (ensure (eq? (and (find-at s name) #t) optional?) "Incorrect linkage of ~a" name))
      '("moi_db_open" "moi_pad_count"))
    (for-each (lambda (name) (ensure (not (find-at s name)) "Unexpected linkage of ~a" name))
      '("moi_net_create" "moi_player_call" "moi_sound_load"))
    (ensure (eq? (and (find-at s "moi_session_call") #t) (and mobile? optional?))
            "Incorrect Android media session linkage")
    (ensure (eq? (and (find-at s "moi_camera_count") #t) (and mac? optional? #t))
            "Incorrect camera linkage")))

;; Guard the uninstrumented compressed core, including the bundled runtime.
;; App assets and opt-in providers have separate workload measurements.
(define (check-size package)
  (let* ([limit (case (string->symbol os)
                  [(windows macos) (* 5 mib)]
                  [(linux) (* 6 mib)]
                  [(android) (* 13 (div mib 2))])]
         [actual (size package)])
    (printf "Core release ~a, ~a bytes (limit ~a)\n" platform-name actual limit)
    (ensure (<= 1 actual limit) "Core package exceeds the ~a budget" platform-name)))

(define (check-package! package optional?)
  (unless optional? (check-size package))
  (when mobile?
    (let ([permissions (aapt "permissions" package)])
      ((if optional? has lacks) permissions "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"
                                           "android.permission.WAKE_LOCK")
      (lacks permissions "android.permission.POST_NOTIFICATIONS")))
  (probe-release package (lambda (data) (inspect data optional?))
    (format "PASS native capabilities ~a ~s" os optional?)))

(for-each (lambda (optional?)
  (save (path app "main.moi") (source optional?))
  (check-package! (built (moi "build" app "--release" "--target" platform-name)) optional?))
  '(#t #f))
