;; Only offer explicit refactors for open application buffers. Never send
;; code in response to a diagnostic, a save action or a code action query.
(define live-targets '("windows" "linux" "macos" "x86_64" "arm64-v8a"))
(define (live-session path target)
  (guard (e [else #f])
    (let* ([prefix (getenv "MOI_SESSION_PREFIX")]
           [dir (and prefix (member target live-targets) (string-append prefix target))])
      (and dir (file-regular? (path+ dir "ready"))
           (let* ([project (source-text (path+ dir "project"))]
                  [normalize (if (eq? (machine-type) 'ta6nt) string-downcase values)])
             (and (starts? (normalize path) (string-append (normalize project) "/"))
                  (cons dir (source-text (path+ dir "ready")))))))))
(define (live-form b from to)
  (define text (buffer-text b))
  (define (blank? i j)
    (and (<= i j) (for-all char-whitespace? (string->list (substring text i j)))))
  (and (null? (buffer-errors b))
       (find (lambda (a)
               (and (memq (head a) '(defn defevent defview defmemo))
                    (id (nth (children a) 1))
                    (or (<= (start a) from to (end a))
                        (and (blank? from (start a)) (blank? (end a) to)))))
             (body b))))
(define (history-actions session offer)
  (define marker (path+ (car session) "history"))
  (define mode (guard (e [else #f]) (and (file-regular? marker) (source-text marker))))
  (define (action text op . args)
    (offer "moi.history" text (list->vector (cons op args))))
  (cond
    [(not mode) (action "Record model history · 60 snapshots, all fields" "record" 60 '#())]
    [else
     (if (equal? mode "running")
         (action "Pause on latest model" "pause")
         (begin
           (action "Step forward one event" "forward")
           (action "Resume from latest model" "resume")
           (action (format "Branch from #~a and discard later events" mode) "branch" (string->number mode))))
     (action "Step back one event" "back")
     (action "Clear history and stop recording" "clear")]))
(define (motion-actions session offer)
  (define marker (path+ (car session) "motion"))
  (define mode (guard (e [else #f]) (and (file-regular? marker) (source-text marker))))
  (offer "moi.motion" "Inspect live animations" '#("list"))
  (when mode
    (if (equal? mode "paused")
        (offer "moi.motion" "Resume selected animation" '#("resume"))
        (offer "moi.motion" "Pause selected animation" '#("pause")))
    (offer "moi.motion" "Step selected animation by 1/60 s" '#("step" "1/60"))
    (offer "moi.motion" "Replay selected animation" '#("replay"))
    (offer "moi.motion" "Reset motion preview" '#("reset"))))
(define (motion-result result)
  (define rows (vector->list (get result "tracks")))
  (define (describe row)
    (format "#~a ~a ~a · ~a → ~a · ~a"
      (get row "id") (get row "key") (get row "slot") (get row "value") (get row "target") (get row "curve")))
  (cond [(get result "reduced") "Reduced motion is active."]
        [(null? rows) "No motion preview. Trigger a transition and use ,motion in the REPL."]
        [(find (lambda (r) (get r "selected")) rows) => describe]
        [else (format "~a · ~a tracks. Use ,motion select #~a ~a in the REPL."
                (describe (car rows)) (length rows) (get (car rows) "id") (get (car rows) "slot"))]))
(define (live-actions path params)
  (define b (hashtable-ref opened path #f))
  (define kinds (get params "context" "only"))
  (define result '())
  (when (and b (equal? (path-extension path) "moi")
             (or (not kinds) (exists (lambda (k) (starts? "refactor.rewrite" k)) (vector->list kinds))))
    (let* ([s (buffer-text b)]
           [form (live-form b (offset-of s (get params "range" "start")) (offset-of s (get params "range" "end")))])
      (for-each
        (lambda (target)
          (let ([session (live-session path target)])
            (define (offer action title . args)
              (let ([label (format "moi: ~a (~a)" title target)])
                (set! result
                  (cons (obj "title" label "kind" "refactor.rewrite"
                             "command" (obj "title" label "command" action
                               "arguments" (list->vector (append (list path target (cdr session)) args))))
                        result))))
            (when session
              (when form
                (offer "moi.replaceLive" (format "Try ~a in running app" (id (cadr (children form))))
                       (start form) (substring s (start form) (end form))))
              (offer "moi.undoLive" "Undo last live edit")
              (when (and form (memq (head form) '(defview defmemo))) (motion-actions session offer))
              (when (and form (eq? (head form) 'defevent)) (history-actions session offer)))))
        live-targets)))
  (list->vector (reverse result)))
(define (execute-live-action params)
  (define cmd (get params "command"))
  (define args (get params "arguments"))
  (define path (vector-ref args 0))
  (define session (live-session path (vector-ref args 1)))
  (define b (hashtable-ref opened path #f))
  (unless (and b session (equal? (cdr session) (vector-ref args 2)))
    (error 'moi "This live session ended. Request code actions again."))
  (cond
    [(equal? cmd "moi.motion")
     (motion-result (json:parse (send-live-command (car session) (cdr session)
                     (string-append "motion\n" (json:stringify (vector-ref args 3))))))]
    [(equal? cmd "moi.history")
      (let* ([request (vector-ref args 3)]
             [s (send-live-command (car session) (cdr session)
                  (string-append "history\n" (json:stringify request)))]
             [result (json:parse s)] [id (get result "selected")])
        (if id
            (let* ([row (find (lambda (item) (= id (get item "id"))) (vector->list (get result "entries")))]
                   [fields (vector->list (get row "fields"))])
              (format "~a #~a · ~a~a"
                (if (get result "paused") "Paused on" "Recording") id (get row "event")
                (if (null? fields) "" (string-append " · changed " (join fields ", ")))))
            "History cleared. Recording is off."))]
    [else
      (send-live-command (car session) (cdr session)
        (cond [(equal? cmd "moi.undoLive") "undo"]
              [(equal? cmd "moi.replaceLive")
               (let* ([offset (vector-ref args 3)] [s (vector-ref args 4)]
                      [form (live-form b offset (+ offset (string-length s)))])
                 (unless (and form (= offset (start form))
                              (equal? s (substring (buffer-text b) offset (end form))))
                   (error 'moi "The definition changed. Request code actions again."))
                 (string-append "replace\n" (json:stringify (vector path s))))]
              [else (error 'moi "Unknown editor command")]))]))
