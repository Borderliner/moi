(library (moi private workers)
  (export perform cancel watch with-workers poll-workers! workers-pending? flush closing? abandon-workers!)
  (import (chezscheme))

  ;; Scheduling is single-threaded. Workers only publish to their own
  ;; mailbox. No worker calls send!, mutates the model or enters SDL.
  (define-record-type pool (fields owner signal (mutable jobs) (mutable sources) (mutable turn)))
  (define-record-type job
    (fields key lane work deadline send lock
            (mutable thread) (mutable progress) (mutable result) (mutable cancelled?)))
  (define scope (make-thread-parameter #f))
  (define (owner)
    (let ([p (scope)])
      (unless (and p (= (pool-owner p) (get-thread-id)))
        (error 'perform "worker effects must be scheduled from update"))
      p))
  (define (expired? j)
    (and (job-deadline j) (>= (real-time) (job-deadline j))))
  (define (cancel-job! j)
    (with-mutex (job-lock j) (job-cancelled?-set! j #t)))
  ;; A source owns no worker slot. A producer can only mark it ready and
  ;; wake the host. Polling, event construction and cleanup stay on the
  ;; app thread. Repeated wakes coalesce until the next drain.
  (define-record-type source
    (fields key send lock (mutable ready?) (mutable stopped?) (mutable poll) (mutable dispose)))
  (define (dispose! s)
    (let ([first? (with-mutex (source-lock s)
                    (and (not (source-stopped? s))
                         (begin (source-stopped?-set! s #t) #t)))])
      (when first? ((source-dispose s)))))
  (define (detach! p s)
    (pool-sources-set! p (remq s (pool-sources p)))
    (dispose! s))
  (define (watch key start)
    (unless (procedure? start) (error 'watch "expected a subscription setup procedure"))
    (lambda (send!)
      (let* ([p (owner)] [s (make-source key send! (make-mutex) #t #f #f void)]
             [signal (pool-signal p)])
        (define (wake!)
          (with-mutex (source-lock s)
            (unless (or (source-stopped? s) (source-ready? s))
              (source-ready?-set! s #t)
              (signal))))
        (cancel-key! p key)
        (when (>= (length (pool-sources p)) 64) (error 'watch "too many active subscriptions"))
        (let-values ([(poll dispose) (start wake!)])
          (unless (and (procedure? poll) (procedure? dispose))
            (when (procedure? dispose) (dispose))
            (error 'watch "setup must return poll and cleanup procedures"))
          (source-poll-set! s poll)
          (source-dispose-set! s dispose)
          (pool-sources-set! p (cons s (pool-sources p)))
          (signal)))))
  (define (poll-source! p s limit)
    (when (with-mutex (source-lock s)
            (and (not (source-stopped? s)) (source-ready? s)
                 (begin (source-ready?-set! s #f) #t)))
      (let loop ([budget limit])
        (let ([event ((source-poll s))])
          (cond [(eof-object? event) (detach! p s)]
                [event
                 ((source-send s) event)
                 (if (> budget 1) (loop (- budget 1))
                     (begin
                       (with-mutex (source-lock s) (source-ready?-set! s #t))
                       ((pool-signal p))))])))))
  (define (dispose-all! sources)
    (unless (null? sources)
      (dynamic-wind void (lambda () (dispose! (car sources)))
        (lambda () (dispose-all! (cdr sources))))))
  (define (cancel-key! p key)
    (for-each (lambda (s) (when (equal? (source-key s) key) (detach! p s))) (pool-sources p))
    (for-each (lambda (j) (when (equal? (job-key j) key) (cancel-job! j))) (pool-jobs p)))
  (define (cancel key) (lambda (send!) (cancel-key! (owner) key)))
  (define (launch! j)
    (define (stopped?)
      (with-mutex (job-lock j) (or (job-cancelled? j) (expired? j))))
    (define (progress! value)
      ;; Progress may arrive faster than vsync. Keep only the latest value.
      (with-mutex (job-lock j)
        (unless (or (job-cancelled? j) (expired? j))
          (job-progress-set! j (cons 'progress value)))))
    (job-thread-set! j
      (fork-thread
        (lambda ()
          (parameterize ([scope #f])
            (let ([result
                    (guard (e [else (cons 'failed e)])
                      (cons 'done (and (not (stopped?)) ((job-work j) progress! stopped?))))])
              (with-mutex (job-lock j)
                (job-result-set! j (if (expired? j) '(timeout . #f) result)))))))))
  (define closing? (make-thread-parameter #f))
  ;; During stop, keep completed jobs addressable by key until all flush
  ;; effects have run. Only the target and its lane predecessors may start.
  (define (schedule! p target)
    (let* ([running (filter job-thread (pool-jobs p))]
           [lane-key (and target (job-lane target))])
      (let loop ([jobs (pool-jobs p)] [count (length running)] [busy (map job-lane running)])
        (unless (or (null? jobs) (>= count 4))
          (let* ([j (car jobs)] [lane (job-lane j)]
                 [start? (and (or (not target) (eq? j target) (and lane-key (equal? lane lane-key)))
                              (not (job-thread j)) (not (job-result j))
                              (not (job-cancelled? j)) (not (expired? j))
                              (or (not lane) (not (member lane busy))))])
            (when start? (launch! j))
            (unless (eq? j target)
              (if start?
                  (loop (cdr jobs) (+ count 1) (cons lane busy))
                  (loop (cdr jobs) count busy))))))))
  (define perform
    (case-lambda
      [(key work) (perform key work #f #f)]
      [(key work timeout) (perform key work timeout #f)]
      [(key work timeout lane)
       (unless (and (procedure? work)
                    (or (not timeout) (and (real? timeout) (positive? timeout) (finite? timeout))))
         (error 'perform "expected a worker and an optional positive timeout in seconds"))
       (lambda (send!)
         (let* ([p (owner)]
                [deadline (and timeout (+ (real-time) (ceiling (* timeout 1000))))]
                [j (make-job key lane work deadline send! (make-mutex) #f #f #f #f)])
           (cancel-key! p key)
           (let ([jobs (filter (lambda (other) (or (job-thread other) (not (job-cancelled? other))))
                               (pool-jobs p))])
             (when (>= (length jobs) 64) (error 'perform "the worker queue is full"))
             (pool-jobs-set! p (append jobs (list j))))
           (schedule! p (and (closing?) j))))]))
  (define (deliver j entry)
    (when entry ((job-send j) (list 'worker (job-key j) (car entry) (cdr entry)))))
  (define (retain? j paused? quota)
    (let-values ([(progress result finished?)
                  (with-mutex (job-lock j)
                    (let* ([cancelled? (job-cancelled? j)] [result (job-result j)]
                           [timeout? (and (not result) (expired? j))]
                           [progress (job-progress j)])
                      ;; A suspended app keeps just the latest progress in this
                      ;; mailbox. A terminal result supersedes it.
                      (unless paused? (job-progress-set! j #f))
                      (when timeout? (job-cancelled?-set! j #t))
                      (values (and (not paused?) (not cancelled?) (not timeout?) progress)
                              (and (not cancelled?) (if timeout? '(timeout . #f) result))
                              (or result (and (not (job-thread j)) (job-cancelled? j))))))])
      (when (and finished? (job-thread j)) (thread-join (job-thread j)))
      ;; With a single free slot, completion supersedes coalesced progress.
      (when (or (not result) (> quota 1)) (deliver j progress))
      (deliver j result)
      (not finished?)))
  (define (workers-pending?) (pair? (pool-jobs (owner))))
  ;; A new development branch keeps the pool and its lane ordering. In-flight
  ;; jobs must retain their slots until they finish, even after cancellation.
  (define (abandon-workers!)
    (let* ([p (owner)] [sources (pool-sources p)])
      (pool-sources-set! p '())
      (for-each cancel-job! (pool-jobs p))
      (dispose-all! sources)))
  (define poll-workers!
    (case-lambda
      [() (poll-workers! #f 1024)]
      [(paused?) (poll-workers! paused? 1024)]
      [(paused? room)
       (let* ([p (owner)] [sources (if paused? '() (pool-sources p))] [jobs (pool-jobs p)]
              [watches (length sources)] [count (+ watches (length jobs))])
         (when (positive? count)
           ;; Divide available slots before pulling from a mailbox. At
           ;; capacity even one slot rotates across both kinds of producer.
           (let* ([quota (div room count)] [start (pool-turn p)]
                  [cursor -1] [limit (max 1 (min 16 (div 32 (max 1 watches)) quota))])
             (define (admit?)
               (or (positive? quota)
                   (begin (set! cursor (+ cursor 1)) (< (mod (- cursor start) count) room))))
             (when (zero? quota) (pool-turn-set! p (mod (+ start room) count)))
             (for-each (lambda (s) (when (admit?) (poll-source! p s limit))) sources)
             (unless (null? jobs)
               (pool-jobs-set! p
                 (filter
                   (lambda (j)
                     (if (admit?) (retain? j paused? quota)
                         (begin (reap! j) (or (job-thread j) (not (job-cancelled? j))))))
                   jobs))
               (schedule! p #f)))))]))
  ;; A stop effect can wait for an existing lane writer or a final snapshot.
  ;; Never re-enter update or consume a subscription while closing.
  (define (reap! j)
    (when (and (job-thread j) (with-mutex (job-lock j) (job-result j)))
      (thread-join (job-thread j))
      (job-thread-set! j #f)))
  (define (flush key seconds)
    (unless (and (real? seconds) (finite? seconds) (< 0 seconds) (<= seconds 30))
      (error 'flush "expected a positive shutdown budget of at most 30 seconds" seconds))
    (lambda (send!)
      (unless (closing?) (error 'flush "return this effect from stop only"))
      (let* ([p (owner)] [end (+ (real-time) (ceiling (* seconds 1000)))]
             [target (find (lambda (j) (and (equal? (job-key j) key) (not (job-cancelled? j))))
                           (pool-jobs p))])
        (when target
          (let wait ()
            (for-each reap! (pool-jobs p))
            (let ([result (with-mutex (job-lock target) (job-result target))])
              (cond [(and result (eq? (car result) 'done)) (void)]
                    [(and result (eq? (car result) 'failed)) (raise (cdr result))]
                    [(or result (job-cancelled? target) (expired? target) (>= (real-time) end))
                     (cancel-job! target)
                     (error 'flush "shutdown deadline elapsed" key)]
                    [else (schedule! p target)
                          (sleep (make-time 'time-duration 2000000 0)) (wait)])))))))
  (define with-workers
    (case-lambda
      [(thunk) (with-workers thunk void)]
      [(thunk signal)
       (let ([p (make-pool (get-thread-id) signal '() '() 0)])
         (parameterize ([scope p])
           (dynamic-wind void thunk
             (lambda ()
               (for-each cancel-job! (pool-jobs p))
               (dynamic-wind void (lambda () (dispose-all! (pool-sources p)))
                 (lambda ()
                   (for-each (lambda (j) (when (job-thread j) (thread-join (job-thread j))))
                             (pool-jobs p))))))))])))
