(import (chezscheme) (only (moi test) expect expect-raises) (prefix (moi) moi:) (prefix (moi async) async:) (prefix (moi reactive) r:) (moi private timers)
        (only (moi private native) mock!) (only (moi private loop) run-ui))

;; Equal deadlines preserve insertion order. Late ticks coalesce and still
;; carry the full elapsed time. Replacement and cancellation share a key.
(let* ([alarms (schedule '() 0 (every 'motion 1/10))]
       [alarms (schedule alarms 0 (after 'reset 1/10))])
  (let-values ([(event rest) (pop-due alarms 7/20)])
    (expect event => '(timer motion 7/20))
    (let-values ([(event rest) (pop-due rest 7/20)])
      (expect event => '(timer reset 7/20))
      (expect (= (next-deadline rest) 2/5))
      (let ([new (schedule rest 1 (after 'motion 2))])
        (expect (= (next-deadline new) 3))
        (expect (null? (schedule new 1 (cancel 'motion))))))))
(for-each
  (lambda (n) (expect-raises condition? (every 'bad n)))
  '(0 -1 +inf.0 +nan.0 0.0001))

(define clock 0)
(define events '())
(define views '())
(define closed 0)
(define frames 0)
(define messages '())
(define input '())
(define (record! message) (set! messages (cons message messages)))
(mock! 'poll
  (lambda ()
    (let ([step (car input)])
      (set! input (cdr input))
      (set! clock (car step))
      (cadr step))))
(mock! 'seconds (lambda () clock))
(mock! 'active (lambda () 1))
(mock! 'pointer-x (lambda () 15))
(mock! 'pointer-y (lambda () 32))
(mock! 'log-line record!)
(mock! 'delay-ms (lambda (n) (expect (<= 0 n 50))))
(define waits '())
(mock! 'wait-event (lambda (n) (expect (<= 1 n 500)) (set! waits (cons n waits))))
(mock! 'close-sensor (lambda () (set! closed (+ closed 1))))
(mock! 'present (lambda () (set! frames (+ frames 1))))

(define (update model event)
  (set! events (cons event events))
  (case (car event)
    [(start) (moi:with-effects model (moi:every 'clock 1.0))]
    [(tap) (moi:with-effects (+ model 1)
             (lambda (send!)
               (send! '(a)) (send! '(b))
               (expect (eq? (caar events) 'tap))))]
    [(a) (moi:with-effects (+ model 1) (moi:dispatch '(c)))]
    [(b c timer) (+ model 1)]
    [else model]))
(set! input '((0 0) (0.25 0) (0.5 2) (0.5 3) (20 2) (40 4)
              (40.5 0) (40.75 5) (40.8 1)))
(moi:run 0 update (lambda (model) (set! views (cons model views))))
(expect (zero? ((scheme-start))))
(expect (reverse events) => '((start) (tap 15 32) (a) (b) (c) (pause) (resume)
                  (timer clock 1.0) (stop)))
(expect (reverse views) => '(0 4 4 5 5))
(expect (= frames 5))
(expect (= closed 2))

;; Failures report the phase, originating event and original condition.
(for-each
  (lambda (phase)
    (define issue #f)
    (define before closed)
    (define (fail at) (when (eq? at phase) (error 'fixture "test failure")))
    (set! input '((0 0) (1 1)))
    (moi:run #f
      (lambda (model event)
        (fail 'update)
        (moi:with-effects model (lambda (send!) (fail 'effect))))
      (lambda (model) (fail 'view))
      (lambda (failure) (set! issue failure)))
    (expect (= 1 ((scheme-start))))
    (expect (= closed (+ 1 before)))
    (expect (moi:failure? issue))
    (expect (eq? (moi:failure-phase issue) phase))
    (expect (moi:failure-event issue) => '(start))
    (expect (condition? (moi:failure-condition issue))))
  '(update effect view))
(display "PASS model, event order, timers, lifecycle, redraws and callback errors\n")

;; UI-only input can invalidate a view without replacing the app model.
;; A regular app receives only its legacy tap events.
(set! events '())
(set! views '())
(set! input '((0 0) (0.25 6) (0.5 2) (0.6 3) (4 4) (5 1)))
(run-ui 0
  (lambda (state event)
    (set! events (cons event events))
    (if (eq? (car event) 'pressed) (+ state 1) state))
  (lambda (state now) (set! views (cons state views)) #f) #f
  (lambda (code now) (values #t (and (= code 2) '(pressed)))))
(expect (zero? ((scheme-start))))
(expect (reverse events) => '((start) (pressed) (pause) (resume) (stop)))
(expect (reverse views) => '(0 0 1 1))
(display "PASS UI invalidation and message delivery\n")

;; A view can request more frames without updating the model. Pause must
;; not consume time, and the final frame cancels all further redraws.
(set! views '())
(set! input '((0 0) (.125 0) (.25 0) (.25 3) (20 4) (20.125 0) (20.5 0) (21 0) (22 1)))
(run-ui 0 (lambda (state event) state)
  (lambda (state now)
    (set! views (cons now views))
    (and (< now .75) .25))
  #f (lambda (code now) (values #f #f)))
(expect (zero? ((scheme-start))))
(expect (reverse views) => '(0.0 0.25 0.25 0.75))
(display "PASS frame scheduling, background freeze and idle suspension\n")

(set! waits '())
(set! input '((0 0) (0 0) (.03125 0) (.03125 0) (.04 2) (.05 1)))
(set! events '())
(moi:run 0
  (lambda (state event)
    (set! events (cons (car event) events))
    (case (car event)
      [(start) (moi:with-effects state (moi:after 'soon .03125))]
      [(timer tap) (+ state 1)]
      [else state]))
  (lambda (_) (void)))
(expect (zero? ((scheme-start))))
(expect (reverse waits) => '(32 500))
(expect (reverse events) => '(start timer tap stop))
(display "PASS deadline-aware idle waits and input delivery\n")

(set! events '())
(mock! 'link-url (lambda () "folio://note/32"))
(set! input '((0 7) (1 3) (5 4) (5 7) (6 1)))
(moi:run 0 (lambda (m e) (set! events (cons e events)) m) (lambda (_) (void)))
(expect (zero? ((scheme-start))))
(expect (reverse events) => '((start) (open-url "folio://note/32") (pause) (resume)
                  (open-url "folio://note/32") (stop)))
(display "PASS initial and resumed link events\n")

(set! events '())
(mock! 'link-url (lambda () "C:/Local files/سلام (50%).mp4"))
(set! input '((0 11) (1 3) (2 11) (5 4) (6 1)))
(moi:run 0 (lambda (m e) (set! events (cons e events)) m) (lambda (_) (void)))
(expect (zero? ((scheme-start))))
(expect (reverse events) => '((start) (open-file "C:/Local files/سلام (50%).mp4")
                              (pause) (resume) (open-file "C:/Local files/سلام (50%).mp4") (stop)))
(display "PASS Unicode document opens at launch and while suspended\n")

(define amount (r:signal 0))
(set! views '())
(set! input '((0 0) (.2 6) (.3 6) (.4 0) (1 1)))
(run-ui 'stable
  (lambda (model event)
    (when (eq? (car event) 'write) (r:batch (r:set-value! amount 1) (r:set-value! amount 1)))
    model)
  (lambda (model now) (set! views (cons (r:get amount) views)) #f) #f
  (lambda (code now) (values #f '(write))))
(expect (zero? ((scheme-start))))
(expect (reverse views) => '(0 1))
(display "PASS signal writes invalidate an unchanged model and equal writes stay idle\n")

;; Keep a producer permanently ready through 100 suspension cycles.
(mock! 'wake-event void)
(let ([reads 0] [received 0] [disposals 0] [at-pause 0] [resumes 0])
  (set! input (append (apply append (make-list 100
    (append '((0 3)) (make-list 200 '(0 0)) '((0 4))))) '((1 1))))
  (moi:run 0
    (lambda (m e)
      (case (car e)
        [(start) (moi:with-effects m
                   (async:watch 'stream (lambda (wake!)
                     (values (lambda () (set! reads (+ reads 1)) '(packet))
                             (lambda () (set! disposals (+ 1 disposals)))))))]
        [(pause) (set! at-pause reads) m]
        [(resume) (expect reads => at-pause) (set! resumes (+ 1 resumes)) m]
        [(packet) (set! received (+ received 1)) m]
        [else m]))
    (lambda (_) (void)))
  (expect (zero? ((scheme-start))))
  (expect (list reads received disposals resumes) => '(1600 1600 1 100)))
(let ([accepted 0] [handled 0])
  (set! input (append (make-list 30 '(0 0)) '((1 1))))
  (moi:run 0 (lambda (m e)
    (case (car e)
      [(start) (moi:with-effects m (lambda (send!)
                 (do ([i 0 (+ i 1)]) ((= i 10000))
                   (when (send! (list 'packet i)) (set! accepted (+ accepted 1))))))]
      [(packet) (expect handled => (cadr e)) (set! handled (+ handled 1)) m]
      [else m])) (lambda (_) (void)))
  (expect (zero? ((scheme-start))))
  (expect (list accepted handled) => '(1024 1024)))
(display "PASS bounded dispatch and repeated suspend/resume under subscription flood\n")

;; Stop before the debounced save. Complete the last snapshot on its lane.
(let ([writes '()] [expired? #f])
  (define (write-job key)
    (async:perform key (lambda (progress cancelled?)
      (sleep (make-time 'time-duration 5000000 0))
      (set! writes (cons key writes))) #f 'db))
  (set! input '((0 0) (.1 1)))
  (moi:run 0 (lambda (m e)
    (case (car e)
      [(start) (moi:with-effects m (write-job 'earlier) (moi:after 'draft .35))]
      [(stop) (moi:with-effects m (write-job 'latest) (async:flush 'latest 2))]
      [(timer) (set! expired? #t) m]
      [else m])) (lambda (_) (void)))
  (expect (zero? ((scheme-start))))
  (expect (not expired?))
  (expect writes => '(latest earlier)))
(for-each (lambda (mode)
  (let ([error-phase #f] [disposed 0])
    (set! input '((0 0) (.01 1)))
    (moi:run 0 (lambda (m e)
      (case (car e)
        [(start) (moi:with-effects m (async:watch 'clean (lambda (_)
                   (values (lambda () #f) (lambda () (set! disposed (+ disposed 1)))))))]
        [(stop) (moi:with-effects m
          (async:perform 'pending (lambda (_ cancelled?)
            (if (eq? mode 'failure) (error 'fixture "failed write")
              (let loop () (unless (cancelled?) (sleep (make-time 'time-duration 1000000 0)) (loop))))))
          (async:flush 'pending .05))]
        [else m])) (lambda (_) (void))
      (lambda (failure) (set! error-phase (moi:failure-phase failure))))
    (expect (= 1 ((scheme-start))))
    (expect error-phase => 'effect)
    (expect disposed => 1))) '(failure timeout))
(display "PASS ordered final writes, failure, timeout and cleanup\n")

;; Retire independent writes in a predictable order. B fails before A
;; completes, including when the stop effects flush A first.
(for-each
 (lambda (order)
   (let ([phases '()] [failed? (make-mutex)] [started? #f])
     (define (a report cancelled?)
       (let wait ()
         (unless (or (cancelled?) (with-mutex failed? started?))
           (sleep (make-time 'time-duration 1000000 0)) (wait)))
       (sleep (make-time 'time-duration 20000000 0)) 'saved)
     (define (b report cancelled?)
       (with-mutex failed? (set! started? #t))
       (error 'second "failed second write"))
     (set! input '((0 1)))
     (moi:run 0 (lambda (m e)
       (if (eq? (car e) 'stop)
           (moi:with-effects m (async:perform 'a a) (async:perform 'b b)
             (async:flush (car order) 2) (async:flush (cadr order) 2)) m))
       (lambda (_) (void))
       (lambda (issue)
         (set! phases (cons (list (moi:failure-phase issue)
                                  (condition-who (moi:failure-condition issue))) phases))))
     (expect (= 1 ((scheme-start))))
     (expect phases => '((effect second)))))
 '((a b) (b a)))

;; Completion of the requested job must not start a later writer on its lane.
(let ([writes '()])
  (define (save key)
    (async:perform key (lambda (report cancelled?) (set! writes (cons key writes))) #f 'store))
  (set! input '((0 1)))
  (moi:run 0 (lambda (m e)
    (if (eq? (car e) 'start)
        (moi:with-effects m (save 'first) (save 'requested) (save 'later))
        (moi:with-effects m (async:flush 'requested 2))))
    (lambda (_) (void)))
  (expect (= 0 ((scheme-start))))
  (expect writes => '(requested first)))
(display "PASS independent flush failures in both orders and shutdown lane boundaries\n")

(for-each
 (lambda (primary?)
   (let ([phases '()] [disposed '()])
     (define (listen id)
       (async:watch id (lambda (wake!)
         (values (lambda () #f)
           (lambda ()
             (set! disposed (cons id disposed))
             (when (= id 2) (error 'listener "release failed")))))))
     (set! input '((0 1)))
     (moi:run 0 (lambda (m e)
       (case (car e)
         [(start) (moi:with-effects m (listen 1) (listen 2) (listen 3))]
         [else (if primary? (error 'stop "primary") m)]))
       (lambda (_) (void))
       (lambda (issue) (set! phases (cons (moi:failure-phase issue) phases))))
     (expect (= 1 ((scheme-start))))
     (expect disposed => '(1 2 3))
     (expect phases => (if primary? '(update) '(cleanup)))))
 '(#f #t))
(display "PASS disposer failure isolation and primary error precedence\n")

;; A self-replenishing FIFO leaves a constant backlog. Every ready
;; subscription must still make progress, including at the hard limit.
(for-each
 (lambda (depth)
   (let ([seen (make-vector 5 0)] [handled 0])
     (define (stream id)
       (async:watch id (lambda (wake!) (values (lambda () (list 'ready id)) void))))
     (define (packet send!) (send! '(packet)))
     (set! input (append '((0 3) (0 0) (0 4)) (make-list 48 '(0 0)) '((1 1))))
     (moi:run 0 (lambda (m e)
       (case (car e)
         [(start) (moi:with-effects m
           (stream 0) (stream 1) (stream 2) (stream 3) (stream 4)
           (lambda (send!)
             (do ([i 0 (+ i 1)]) ((= i depth)) (expect (packet send!)))
             (when (= depth 1024) (expect (not (packet send!))))))]
         [(packet) (set! handled (+ handled 1)) (moi:with-effects m packet)]
         [(ready) (let ([i (cadr e)]) (vector-set! seen i (+ 1 (vector-ref seen i)))) m]
         [else m])) (lambda (_) (void)))
     (expect (= 0 ((scheme-start))))
     (expect (>= handled depth))
     (expect (for-all positive? (vector->list seen)))))
 '(832 833 1023 1024))
(display "PASS sustained dispatch leaves a fair turn for every subscription\n")
