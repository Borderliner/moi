(library (demo model)
  (export initial update model-taps model-motion? model-raised? model-charge model-reading)
  (import (chezscheme) (prefix (moi) moi:))

  (define-record-type model (fields taps motion? raised? charge reading))
  (define initial (make-model 0 #f #f #f #f))

  (define (read-charge send!)
    (send! (list 'charge (moi:battery))))
  (define (read-motion send!)
    (send! (list 'sample (moi:accelerometer))))

  (define (update state event)
    (define taps (model-taps state))
    (define motion? (model-motion? state))
    (define raised? (model-raised? state))
    (define charge (model-charge state))
    (define reading (model-reading state))
    (case (car event)
      [(start) (moi:with-effects state read-charge (moi:every 'battery 15))]
      [(resume) (if motion? (moi:with-effects state read-motion) state)]
      [(charge)
       (if (eqv? charge (cadr event)) state
           (make-model taps motion? raised? (cadr event) reading))]
      [(sample)
       (if (and motion? (not (equal? reading (cadr event))))
           (make-model taps motion? raised? charge (cadr event))
           state)]
      [(timer)
       (case (cadr event)
         [(battery) (moi:with-effects state read-charge)]
         [(settle) (make-model taps motion? #f charge reading)]
         [(sample) (moi:with-effects state read-motion
                     (moi:after 'sample (if reading 0.08 1.0)))]
         [else state])]
      [(tap)
       (let ([x (cadr event)] [y (caddr event)])
         (cond
           [(and (<= 24 x 335) (<= 529 y 598))
            (if (>= x 180)
                (moi:with-effects (make-model taps #t #f charge #f)
                  (lambda (_) (moi:log-line "motion"))
                  read-motion (moi:after 'sample 0.08))
                (moi:with-effects (make-model taps #f #f charge #f)
                  (moi:cancel 'sample)
                  (lambda (_) (moi:close-sensor) (moi:log-line "hello"))))]
           [motion? state]
           [else
            (moi:with-effects (make-model (+ 1 taps) #f #t charge #f)
              (moi:after 'settle 0.22)
              (lambda (_)
                (moi:haptic)
                (moi:log-line (format "taps: ~a" (+ 1 taps)))))]))]
      [else state])))
