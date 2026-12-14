(library (moi private workers)
  (export perform cancel with-workers poll-workers! workers-pending?)
  (import (chezscheme))

  ;; Scheduling is single-threaded. Workers only publish to their own
  ;; mailbox. No worker calls send!, mutates the model or enters SDL.
  (define-record-type pool (fields owner (mutable jobs)))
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
  (define (cancel-key! p key)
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
  (define (schedule! p)
    (let* ([running (filter job-thread (pool-jobs p))]
           [count (length running)] [busy (map job-lane running)])
      (for-each
        (lambda (j)
          (let ([lane (job-lane j)])
            (when (and (< count 4) (not (job-thread j)) (not (job-cancelled? j))
                       (not (expired? j)) (or (not lane) (not (member lane busy))))
              (launch! j)
              (set! count (+ count 1))
              (set! busy (cons lane busy)))))
        (pool-jobs p))))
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
           (schedule! p)))]))
  (define (deliver j entry)
    (when entry ((job-send j) (list 'worker (job-key j) (car entry) (cdr entry)))))
  (define (retain? j)
    (let-values ([(progress result finished?)
                  (with-mutex (job-lock j)
                    (let* ([cancelled? (job-cancelled? j)] [result (job-result j)]
                           [timeout? (and (not result) (expired? j))]
                           [progress (job-progress j)])
                      (job-progress-set! j #f)
                      (when timeout? (job-cancelled?-set! j #t))
                      (values (and (not cancelled?) (not timeout?) progress)
                              (and (not cancelled?) (if timeout? '(timeout . #f) result))
                              (or result (and (not (job-thread j)) (job-cancelled? j))))))])
      (when (and finished? (job-thread j)) (thread-join (job-thread j)))
      (deliver j progress)
      (deliver j result)
      (not finished?)))
  (define (workers-pending?) (pair? (pool-jobs (owner))))
  (define (poll-workers!)
    (let ([p (owner)])
      (unless (null? (pool-jobs p))
        (pool-jobs-set! p (filter retain? (pool-jobs p)))
        (schedule! p))))
  (define (with-workers thunk)
    (let ([p (make-pool (get-thread-id) '())])
      (parameterize ([scope p])
        (dynamic-wind void thunk
          (lambda ()
            (for-each cancel-job! (pool-jobs p))
            (for-each (lambda (j) (when (job-thread j) (thread-join (job-thread j))))
                      (pool-jobs p))))))))
