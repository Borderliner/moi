(define (write-profile s)
  (define data (json:parse s))
  (define samples (array data "samples"))
  (define columns (array data "columns"))
  (define dest (or output (path build "profiles" (cat target "-" (fresh) ".json"))))
  (define (column key values)
    (let ([tail (member key columns)])
      (if tail (map (lambda (r) (vector-ref r (- (length columns) (length tail)))) values) '())))
  (define (ms k) (/ (ref data k 0) 1000.0))
  (ensure (and (eqv? (ref data "schema") 1) (pair? samples)) "No completed frames in this session.")
  (save dest s)
  (printf "Profile ~a | ~a frames | last ~a samples\n" target (ref data "frames") (length samples))
  (printf "Startup   heap ready ~,1f ms   first frame ~,1f ms\n" (ms "heap_ready_us") (ms "first_frame_us"))
  (printf "Memory    process peak ~,1f MiB   Chez ~,1f MiB   Chez peak ~,1f MiB\n"
    (/ (ref data "process_peak_kib" 0) 1024.0) (/ (ref data "chez_bytes" 0) mib) (/ (ref data "chez_peak_bytes" 0) mib))
  (printf "GC        ~a collections   ~,2f ms total\n" (ref data "gc_count") (ms "gc_us"))
  (printf "Window    ~a view builds   ~a component builds   ~,2f ms max GC per interval\n"
    (apply + (column "views" samples)) (apply + (column "components" samples)) (/ (apply max 0 (column "gc_us" samples)) 1000.0))
  (printf "Milliseconds          p50        p95        max\n")
  (for-each (lambda (k)
    (let* ([values (list-sort < (column (cat k "_us")
                       (if (equal? k "interval") (filter (lambda (r) (> (vector-ref r 0) 1)) samples) samples)))]
           [percentile (lambda (p) (/ (list-ref values (- (ceiling (* p (length values))) 1)) 1000.0))])
      (when (pair? values) (printf "~15a~10,3f ~10,3f ~10,3f\n" k (percentile 1/2) (percentile 95/100) (percentile 1)))))
    '("frame" "interval" "update" "view" "layout" "semantics" "draw" "present"))
  (printf "Trace ~a\n" dest))
(define (repl-result r)
  (cond [(equal? r "Result:") ""]
        [(starts? r "Result: ") (drop r 8)]
        [else (fail "Invalid REPL response ~s" r)]))
(define (history-command op args)
  (define (number)
    (let ([n (and (pair? args) (string->number (car args)))])
      (ensure (and (fixnum? n) (> n 0)) "Expected a positive history size or snapshot ID.")
      n))
  (define request
    (cond
      [(equal? op "record")
       (let ([n (number)])
         (ensure (and (<= n 256) (<= (length args) 2)) "Use record N [field,field] with 1 to 256 snapshots.")
         (vector op n (if (null? (cdr args)) '#() (list->vector (map trim (split (cadr args) ","))))))]
      [(equal? op "rewind")
       (ensure (= (length args) 1) "Use rewind ID.")
       (vector op (number))]
      [else
       (ensure (and (null? args) (member op (cons "show" (map symbol->string history-flags))))
               "Use ,history, ,record N [fields], ,pause, ,rewind ID, ,back, ,forward, ,resume, ,branch or ,clear.")
       (vector op)]))
  (let ([s (control (cat "history\n" (json:stringify request)))])
    (if (option 'json) (printf "~a\n" s)
        (let* ([data (json:parse s)] [selected (ref data "selected")] [rows (array data "entries")])
          (cond
            [(not selected)
             (printf "History off. ~a\n" (ref data "reason"))]
            [else
             (printf "~a | ~a/~a snapshots\n" (if (ref data "paused") "Paused" "Recording")
                     (length rows) (ref data "limit"))
             (for-each
               (lambda (row)
                 (printf "~a #~a ~a  ~a\n" (if (= selected (ref row "id")) ">" " ")
                   (ref row "id") (ref row "event") (join (array row "fields") ", "))) rows)
             (printf "Model #~a  ~a\n" selected (ref data "model"))]))))
  #t)
(define (motion-command words)
  (define args (filter nonempty? (split words " ")))
  (define raw (control (cat "motion\n" (json:stringify (list->vector args)))))
  (define data (json:parse raw))
  (define tracks (array data "tracks"))
  (cond
    [(option 'json) (printf "~a\n" raw)]
    [(equal? args '("copy")) (printf "~a\n" (ref (car tracks) "curve"))]
    [(equal? args '("reset")) (printf "Motion preview reset.\n")]
    [(ref data "reduced") (printf "Reduced motion is active.\n")]
    [(null? tracks) (printf "No mounted animations. Trigger a transition first.\n")]
    [else
     (for-each
       (lambda (row)
         (printf "~a #~a ~a ~a ~a  ~a → ~a  velocity ~a  ~a  ~a\n"
           (if (ref row "selected") ">" " ") (ref row "id") (ref row "component")
           (ref row "key") (ref row "slot") (ref row "value") (ref row "target")
           (ref row "velocity") (ref row "curve")
           (cond [(ref row "paused") "paused"] [(ref row "moving") "playing"] [else "settled"])))
       tracks)])
  #t)
(define (repl!)
  (define (send s) (printf "~a\n" (control s)) #t)
  (define (evaluate file s)
    (if file
        (guard (e [(find-at (with-output-to-string (lambda () (display-condition e))) "unexpected end-of-file") #f])
          (and (pair? (definition-forms file s))
               (send (cat "replace\n" (json:stringify (vector file s))))))
        (let ([r (control (cat (if (option 'scheme) "scheme\n" "eval\n") s))])
          (if (equal? r "Incomplete") #f (begin (printf "~a\n" (repl-result r)) #t)))))
  (cond [(find option '(undo save edits)) => (lambda (k) (send (symbol->string k)))]
        [(option 'expression) => (lambda (s) (ensure (evaluate (option 'replace) s) "Incomplete Scheme expression."))]
        [else
         (printf "moi REPL (~a). Use model, dispatch! and (ui-tree). Type ,motion, ,record 60, ,history, ,replace FILE, ,edits, ,undo, ,save or ,quit.\n" target)
         (let loop ([file #f] [buffer ""])
           (display (if (or file (nonempty? buffer)) "... " "moi> ") (current-error-port)) (flush-output-port (current-error-port))
           (let* ([line (get-line (current-input-port))] [cmd (and (string? line) (trim line))])
             (cond [(or (not cmd) (equal? cmd ",quit")) (void)]
                   [(equal? cmd ",cancel") (loop #f "")]
                   [(and (not file) (equal? buffer "") (starts? cmd ",replace ")) (loop (trim (drop cmd 9)) "")]
                   [else
                    (let* ([s (cat buffer line "\n")]
                           [done? (guard (e [else (display-condition e) (newline) #t])
                                    (cond
                                      [(and (not file) (equal? buffer "") (member cmd '(",edits" ",undo" ",save")))
                                       (send (drop cmd 1))]
                                      [(and (not file) (equal? buffer "")
                                            (or (equal? cmd ",motion") (starts? cmd ",motion ")))
                                       (motion-command (drop cmd 7))]
                                      [(and (not file) (equal? buffer "") (starts? cmd ","))
                                       (let ([args (filter nonempty? (split (drop cmd 1) " "))])
                                         (history-command (if (or (null? args) (equal? (car args) "history"))
                                                              "show" (car args))
                                                          (if (pair? args) (cdr args) '())))]
                                      [else (evaluate file s)]))])
                      (if done? (loop #f "") (loop file s)))])))]))
(define (goto!)
  (let loop ([start (real-time)])
    (let ([selection (json:parse (control "selection"))])
      (if (eq? #t (ref selection "picking"))
          (begin (when (> (- (real-time) start) 60000) (control "reset-inspector") (fail "Selection timed out."))
                 (pause 250) (loop start))
          (let* ([field (string-downcase (option 'site "source"))] [dest (ref selection field)]
                 [file (and (json:object? dest) (ref dest "file"))] [editor (option 'editor)])
            (ensure (and file (file? file) (member (ext file) '("moi" "sls" "ss"))
                         (for-all (lambda (k) (let ([x (ref dest k)]) (and (fixnum? x) (> x 0)))) '("line" "column")))
                    "No mapped ~a for this selection. Try inspect --json." field)
            (let ([location (format "~a:~a:~a" file (ref dest "line") (ref dest "column"))])
              (printf "~a\n" location)
              (when editor
                (spawn (if (string-ci=? editor "code")
                    (list (if windows? (path (getenv "LOCALAPPDATA") "Programs/Microsoft VS Code/Code.exe") "code") "--goto" location)
                    (list (exe "zed") location)) ""))))))))
(define (preview-command)
  (let ([options (filter (lambda (k) (option k)) '(expression width height radius font-size theme disabled selected restore))])
    (cat "preview\n" (json:stringify (apply obj
      (map (lambda (k)
        (cons (if (eq? k 'font-size) "fontSize" (symbol->string k))
              (case k [(width height radius font-size) (string->number (option k))]
                    [(theme) (string-downcase (option k))] [else (option k)]))) options))))))
(define (inspect-command)
  (define (send s) (printf "~a\n" (control s)))
  (cond [(eq? action 'repl) (repl!)]
        [(eq? action 'motion) (motion-command (or input ""))]
        [(eq? action 'history)
         (let ([op (find option history-actions)])
           (history-command (if op (symbol->string op) "show")
                            (filter string? (list (and op (option op)) (option 'exclude)))))]
        [(eq? action 'profile) (write-profile (control "profile"))]
        [(eq? action 'preview) (send (if (option 'reset) "close-preview" (preview-command)))]
        [(not (eq? action 'inspect)) (send (symbol->string action))]
        [(or output (option 'json))
         (ensure (not (or (exists option '(pick editor site reset speed)) (and output (option 'json))))
                 "Use --json or --output on its own with inspect.")
         (if output
             (begin
               (ensure (string-ci=? (ext output) "html") "Choose an .html file for the inspector report.")
               (save output (replace (replace (text "tools/live/inspector.html") "__MOI_TARGET__" target)
                                     "__MOI_SNAPSHOT__" (base64 (string->utf8 (control "visual")))))
               (printf "Inspector report ~a\n" output))
             (send "visual"))]
        [(option 'speed) (send (cat "speed\n" (json:stringify (string->number (option 'speed)))))]
        [(option 'reset) (send "reset-inspector")]
        [else (when (option 'pick) (send "pick"))
              (cond [(or (option 'editor) (option 'site)) (goto!)] [(not (option 'pick)) (send "inspect")])]))
