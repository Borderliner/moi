(library (moi private loop)
  (export run run-app run-ui failure? failure-phase failure-event failure-condition)
  (import (chezscheme) (prefix (moi private trace) trace:) (moi private diagnostics) (moi private native) (moi private permissions)
          (prefix (moi private media-events) media:)
          (only (moi private preferences) preferences-changed?)
          (moi private timers) (only (moi private workers) with-workers poll-workers! workers-pending? closing?)
          (prefix (moi private session) session:) (only (moi private reactive) epoch))

  (define-record-type failure (fields phase event condition))

  (define (report issue)
    (report! (failure-phase issue) (failure-event issue) (failure-condition issue)))

  (define (smoke-check)
    (let ([probe (map (lambda (x) (* x 7)) '(4 5 6))])
      (log-line (format "before GC: ~a" (car (reverse probe))))
      (collect)
      (log-line (format "after GC: ~a" (car (reverse probe))))))

  ;; Each invocation owns its model, queue and timers. Effects may enqueue
  ;; messages, but only the SDL thread enters update and view.
  (define (drive args initial update view on-error legacy? input)
    (define failed? #f)
    (define (fail! issue)
      (set! failed? #t)
      (report issue)
      (when on-error
        (guard (e [else (report (make-failure 'on-error (failure-event issue) e))])
          (on-error issue)))
      1)
    ;; Pool teardown runs after the loop's guard. Preserve a primary
    ;; failure even if disposing a subscription also raises.
    (guard (e [else
               (if failed?
                   (begin (log-line (format "Secondary cleanup failure: ~a"
                                      (with-output-to-string (lambda () (display-condition e))))) 1)
                   (fail! (make-failure 'cleanup '(stop) e)))])
      (with-workers (lambda () (drive* args initial update view fail! legacy? input)) wake-event)))
  (define (drive* args initial update view fail! legacy? input)
    (define model initial)
    (define dirty? #t)
    (define last-change (epoch))
    (define phase 'start)
    (define current '(start))
    (define front '())
    (define back '())
    (define capacity 1024)
    (define queued 0)
    (define overflow? #f)
    (define alarms '())
    (define now 0.0)
    (define previous #f)
    (define redraw +inf.0)
    (define paused? #f)
    (define stopped? #f)

    (define (send! message)
      (unless (and (list? message) (pair? message) (symbol? (car message))
                   (not (memq (car message) '(start stop pause resume tap timer))))
        (error 'dispatch "expected a nonempty list with an application event tag" message))
      (cond [stopped? #f]
            [(>= queued capacity)
             (unless overflow?
               (set! overflow? #t)
               (log-line "event queue full, rejected dispatch"))
             #f]
            [else
             (set! queued (+ queued 1))
             (set! back (cons message back))
             #t]))

    (define (poll-producers! paused?)
      ;; Reset the warning only after a batch worth of space is available.
      (when (<= queued (- capacity 64)) (set! overflow? #f))
      (poll-workers! paused? (- capacity queued)))

    (define (stop!)
      (set! stopped? #t)
      (parameterize ([closing? #t]) (handle '(stop)))
      (close-sensor))

    (define (apply-effect effect)
      (cond [(timer? effect) (set! alarms (schedule alarms now effect))]
            [(procedure? effect) (effect (session:guard-send send!))]
            [else (error 'with-effects "expected a timer command or procedure" effect)]))

    (define (commit! next)
      (unless (eq? model next) (set! dirty? #t))
      (set! model next))

    (define (handle event)
      (set! current event)
      (set! phase 'update)
      (call-with-values (lambda () (update model event))
        (case-lambda
          [(next) (commit! next)]
          [(next effects)
           (commit! next)
           (set! phase 'effect)
           (for-each apply-effect effects)])))

    ;; Bound each batch so a self-dispatching app cannot starve quit or input.
    (define (drain full?)
      (let loop ([budget 64])
        (unless (zero? budget)
          (when (null? front) (set! front (reverse back)) (set! back '()))
          (unless (null? front)
            (let ([event (car front)])
              (set! front (cdr front))
              (set! queued (- queued 1))
              ;; Reserve the first freed slot before the handler can
              ;; replenish a completely full queue. Preserve FIFO order.
              (when full? (set! full? #f) (poll-producers! #f))
              (handle event)
              (loop (- budget 1)))))))

    (define (tick)
      (let-values ([(event remaining) (pop-due alarms now)])
        (when event
          (set! alarms remaining)
          (handle event)
          (tick))))

    (define (route code)
      (set! phase 'input)
      (let-values ([(changed? event) (input code now)])
        (when changed? (set! dirty? #t))
        (when event (handle event))))

    (define (host-message code)
      (if (memv code '(7 11))
          (list (if (= code 11) 'open-file 'open-url) (link-url))
          (let ([fields (call-with-port
                          (open-string-input-port ((foreign-procedure "moi_window_event" () string)))
                          read)])
            ;; File paths and arbitrary text never enter the Scheme reader.
            (if (= code 9)
                (append fields (list ((foreign-procedure "moi_drop_data" () string))))
                fields))))

    (define (deliver! code time)
        (when previous (set! now (+ now (max 0 (- time previous)))))
        (set! previous time)
        (set! phase 'permission)
        (when (and (deliver-permission) legacy?) (set! dirty? #t))
        (when (preferences-changed? time (= code 4))
          (set! dirty? #t)
          (handle '(system-changed)))
        (cond [(memv code '(7 8 9 11))
               (unless (= code 7) (set! dirty? #t))
               (handle (host-message code))]
              [(and input (memv code '(2 6 10))) (route code)]
              [(= code 2) (handle (list 'tap (pointer-x) (pointer-y)))])
        (let ([event (media:media-event time #f)]) (when event (handle event)))
        (set! phase 'worker)
        (let ([full? (= queued capacity)])
          (unless full? (poll-producers! #f))
          (tick)
          (drain full?)))

    (define (frame code)
      (session:poll! model send!
        (lambda (replacement) (set! model replacement) (set! dirty? #t))
        (lambda () (stop!) (set! stopped? #f))
        (lambda ()
          (set! front '()) (set! back '()) (set! queued 0) (set! alarms '())
          (set! overflow? #f) (set! previous #f)))
      (trace:begin-frame!)
      (let ([time (seconds)])
        ;; Keep the live head intact. Historical views never enter update,
        ;; deliver a producer result or advance the application's clock.
        (if (session:paused?) (set! previous #f) (deliver! code time))
        (unless (= (epoch) last-change)
          (set! last-change (epoch))
          (set! dirty? #t))
        (cond
          [(or dirty? (= code 5) (>= now redraw) (and legacy? (= code 2)))
           (set! phase 'view)
           (cond
             [legacy? (set! redraw (+ now (trace:measure 'draw (view time))))]
             [input
              (let ([interval (view (session:visible model) now)])
                (set! redraw (if interval (+ now interval) +inf.0)))]
             [else (trace:measure 'draw (view (session:visible model)) (void))])
           (set! phase 'present)
           (trace:measure 'present (present))
           (trace:finish-frame!)
           (set! dirty? #f)]
          [(session:paused?) (wait-event 40)]
          [(and (null? front) (null? back))
           ;; SDL wakes on input. Mailboxes and permissions are polled,
           ;; while timers and requested frames have their own deadlines.
           (let* ([limit (if (or (workers-pending?) (permission-pending?)) 12 (if (media:listening?) 90 500))]
                  [wait (- (min redraw (next-deadline alarms)) now)]
                  [remaining (- wait (max 0 (- (seconds) time)))])
             (when (positive? remaining)
               (wait-event (exact (ceiling (min limit (* 1000 remaining)))))))])))

    (guard (condition
            [else
             (set! stopped? #t)
             (close-sensor)
             (fail! (make-failure phase current condition))])
      (when (member "--smoke" args) (smoke-check))
      (handle '(start))
      (let loop ()
        (set! phase 'poll)
        (let ([code (poll)])
          (case code
            [(1) (stop!) (log-line "stopped") 0]
            [(3) (set! paused? #t) (set! previous #f)
                 (unless (session:paused?)
                   (when input (route code))
                   (handle '(pause)))
                 (close-sensor) (log-line "paused") (loop)]
            [else
             (when (= code 4)
               (set! paused? #f) (set! dirty? #t)
               (unless (session:paused?) (handle '(resume))) (log-line "resumed"))
             (cond
               [(or paused? (zero? (active)))
                 (unless (session:paused?)
                   ;; A pause can race the native poll. Copy a delivered
                   ;; payload before the next poll reuses its buffer.
                   (when (memv code '(7 8 9 11)) (send! (host-message code)))
                   (when (and input (= code 10))
                     (let-values ([(changed? event) (input code now)])
                       (when event (send! event))))
                   ;; Retire completed workers and unblock queued operations
                   ;; such as draft writes. Messages wait for the next frame.
                   (poll-producers! #t)
                   (when (media:listening?)
                     (let ([event (media:media-event (seconds) #t)]) (when event (handle event))))
                   (set! previous #f))
                 (delay-ms 50)]
               [else (frame code)])
             (loop)])))))

  (define (run-ui initial update view on-error input)
    (scheme-start (lambda args (drive args initial update view on-error #f input))))

  (define (start initial update view on-error mode)
    (scheme-start (lambda args (drive args initial update view on-error (eq? mode 'legacy) #f))))

  (define run
    (case-lambda
      [(initial update view) (run initial update view #f)]
      [(initial update view on-error)
       (session:attach start initial update view on-error 'canvas)]))

  ;; Compatibility adapter for 0.1 applications that return a redraw interval.
  (define (run-app draw tap)
    (define (update model event)
      (when (eq? (car event) 'tap) (apply tap (cdr event)))
      model)
    (session:attach start #f update draw #f 'legacy)))
