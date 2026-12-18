;; Only tools/live/compile.ss puts this library ahead of the empty hooks.
(library (moi private session)
  (export attach poll! refreshed? serve observe! capture? pick-event! sync-capture! paint! motion-time
          paused? visible guard-send)
  (import (chezscheme) (prefix (moi json) json:) (prefix (moi private trace) trace:) (prefix (moi private reactive) r:) (moi private migrate) (moi private console)
          (only (moi private history) paused? visible guard-send)
          (prefix (moi private history) history:)
          (only (moi private workers) abandon-workers!)
          (only (moi private native) seconds log-line))

  (define-record-type application (fields start initial update view on-error mode))
  (define directory #f)
  (define active #f)
  (define candidate #f)
  (define escape #f)
  (define validate #f)
  (define changed #f)
  (define next-check 0.0)
  (define close-devices (foreign-procedure "moi_peripherals_close" () void))

  (define (refreshed?)
    (let ([result changed]) (set! changed #f) result))
  (define (path name) (string-append directory "/" name))
  (define (attach start initial update view on-error mode)
    (when candidate (error 'reload "expected one application entry point"))
    (set! candidate (make-application start initial update view on-error mode)))
  (define (load-app file)
    (set! candidate #f)
    (load-program (path file))
    (unless candidate (error 'reload "missing application entry point"))
    candidate)
  (define (reply message)
    (call-with-output-file (path "reply.tmp")
      (lambda (p) (display message p)) 'replace)
    (rename-file (path "reply.tmp") (path "reply")))
  (define (explain e)
    (string-append "Error: " (with-output-to-string (lambda () (display-condition e)))))
  (define (reload file model accept)
    (let ([app (load-app file)])
      (unless (eq? (application-mode app) (application-mode active))
        (error 'reload "entry point changed, run moi restart"))
      (let ([replacement (migrate (application-initial active) (application-initial app) model)])
        (validate (application-mode app) (application-view app) replacement)
        (reset-console!)
        (set! active app)
        (set! changed #t)
        (history:rebase! replacement)
        (accept replacement)
        "Reloaded")))
  ;; On Windows a request can be visible while the rename handle still
  ;; prevents reads or deletion. Leave it for the next poll. No command may
  ;; run or produce a reply until we have consumed the file.
  (define (take-request)
    (let ([file (path "request")])
      (and (file-exists? file)
           (guard (e [(i/o-error? e) #f])
             (let ([text (call-with-input-file file get-string-all)])
               (delete-file file #t)
               text)))))
  (define (poll! model send! accept finish abandon!)
    (let ([now (seconds)])
      (when (>= now next-check)
        (set! next-check (+ now .04))
        (let ([text (take-request)])
          (when text
            (guard (e [else (reply (explain e))])
              (let* ([input (open-input-string text)]
                     [command (get-line input)])
                (cond
                  [(equal? command "history")
                   (reply
                     (history:command! (json:parse (get-line input)) model
                       (lambda (candidate)
                         (validate (application-mode active) (application-view active) candidate))
                       (lambda (next) (reset-motion!) (set! changed #t) (accept next))
                       (lambda ()
                         (abandon!)
                         (guard (e [else (log-line "History branch subscription cleanup failed")])
                           (abandon-workers!)))))]
                  [(equal? command "reload") (reply (reload "update.so" model accept))]
                  [(equal? command "replace") (reply (reload "trial.so" model accept))]
                  [(equal? command "profile") (reply (trace:snapshot))]
                  [(equal? command "inspect") (reply (inspect-tree))]
                  [(equal? command "visual") (reply (visual-snapshot))]
                  [(equal? command "selection") (reply (selected-source))]
                  [(equal? command "pick")
                   (pick!) (accept model) (reply "Pick a control in the running app.")]
                  [(equal? command "reset-inspector")
                   (reset-inspector!) (accept model) (reply "Inspector reset.")]
                  [(equal? command "motion")
                   (let* ([request (json:parse (get-line input))] [response (motion-command request)])
                     (unless (or (zero? (vector-length request))
                                 (member (vector-ref request 0) '("list" "show" "copy")))
                       (accept model))
                     (reply response))]
                  [(equal? command "speed")
                   (set-speed! (json:parse (get-line input))) (accept model) (reply "Motion speed updated.")]
                  [(equal? command "preview")
                   (let ([message (preview! (json:parse (get-line input)))])
                     (accept model) (reply message))]
                  [(equal? command "close-preview")
                   (reset-preview!) (accept model) (reply "Preview closed.")]
                  [(member command '("eval" "application"))
                   (reply (evaluate input (visible model)
                            (if (paused?) (lambda (_) (error 'dispatch! "Resume or branch first."))
                                (guard-send send!))
                            (equal? command "application")))]
                  [(equal? command "restart")
                   (let ([app (load-app "update.so")])
                     (finish)
                     (close-devices)
                     (escape app))]
                  [(equal? command "stop") (finish) (reply "Stopped") (escape 0)]
                  [else (reply "Unknown development command")]))))))))

  (define (serve root check)
    (set! directory root)
    (set! validate check)
    (scheme-start
      (lambda args
        (guard (e [else (log-line (explain e)) (reply (explain e)) 1])
          (let loop ([app (load-app "initial.so")] [message "Ready"])
            (history:reset!)
            (reset-console!)
            (set! active app)
            (set! changed #t)
            ((application-start app) (application-initial app)
              (lambda (model event) (trace:trace-update (application-update active) model event))
              (lambda args (apply (application-view active) args))
              (lambda (failure)
                (when (application-on-error active) ((application-on-error active) failure)))
              (application-mode app))
            (reply message)
            (let ([result
                    (call/cc
                      (lambda (return)
                        (set! escape return)
                        (parameterize ([r:measure? #t]) (apply (scheme-start) args))))])
              (if (application? result) (loop result "Restarted") result))))))))
