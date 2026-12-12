(library (moi private timers)
  (export after every cancel timer? schedule pop-due next-deadline)
  (import (chezscheme))

  ;; Commands are immutable. Scheduling the same key replaces its previous
  ;; deadline. A small ordered list keeps idle checks constant-time.
  (define-record-type timer (fields key interval repeat?))
  (define-record-type alarm (fields timer last due))

  (define (command who key interval repeat?)
    (unless (symbol? key) (error who "expected a symbol for the timer key" key))
    (unless (and (real? interval) (finite? interval) (>= interval 1/1000))
      (error who "expected a finite interval of at least 0.001 seconds" interval))
    (make-timer key interval repeat?))
  (define (after key interval) (command 'after key interval #f))
  (define (every key interval) (command 'every key interval #t))
  (define (cancel key)
    (unless (symbol? key) (error 'cancel "expected a symbol for the timer key" key))
    (make-timer key #f #f))

  (define (insert alarms entry)
    (if (or (null? alarms) (< (alarm-due entry) (alarm-due (car alarms))))
        (cons entry alarms)
        (cons (car alarms) (insert (cdr alarms) entry))))

  (define (schedule alarms now timer)
    (let ([others (remp (lambda (item)
                          (eq? (timer-key (alarm-timer item)) (timer-key timer)))
                        alarms)]
          [interval (timer-interval timer)])
      (if interval (insert others (make-alarm timer now (+ now interval))) others)))

  (define (next-deadline alarms)
    (if (null? alarms) +inf.0 (alarm-due (car alarms))))

  ;; Pop one at a time. Its handler may cancel another due timer. Preserve
  ;; cadence across slow frames without replaying missed ticks.
  (define (pop-due alarms now)
    (if (< now (next-deadline alarms))
        (values #f alarms)
        (let* ([item (car alarms)] [timer (alarm-timer item)]
               [due (alarm-due item)] [interval (timer-interval timer)])
          (values
            (list 'timer (timer-key timer) (- now (alarm-last item)))
            (if (timer-repeat? timer)
                (let* ([missed (floor (/ (- now due) interval))]
                       [next (+ due (* (+ missed 1) interval))])
                  (insert (cdr alarms)
                    (make-alarm timer now (if (> next now) next (+ now interval)))))
                (cdr alarms)))))))
