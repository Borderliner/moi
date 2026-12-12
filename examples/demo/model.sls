(library (demo model)
  (export initial update model-taps model-motion? model-raised? model-charge model-reading model-drag)
  (import (chezscheme) (prefix (moi) moi:))

  (define-record-type model (fields taps motion? raised? charge reading drag))
  (define initial (make-model 0 #f #f #f #f #f))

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
    (define drag (model-drag state))
    (case (car event)
      [(start) (moi:with-effects state read-charge (moi:every 'battery 15))]
      [(resume) (if motion? (moi:with-effects state read-motion) state)]
      [(charge)
       (if (eqv? charge (cadr event)) state
           (make-model taps motion? raised? (cadr event) reading drag))]
      [(sample)
       (if (and motion? (not (equal? reading (cadr event))))
           (make-model taps motion? raised? charge (cadr event) drag)
           state)]
      [(timer)
       (case (cadr event)
         [(battery) (moi:with-effects state read-charge)]
         [(settle) (make-model taps motion? #f charge reading drag)]
         [(sample) (moi:with-effects state read-motion
                     (moi:after 'sample (if reading 0.08 1.0)))]
         [else state])]
      [(motion)
       (moi:with-effects (make-model taps #t #f charge #f #f)
         (lambda (_) (moi:log-line "motion"))
         read-motion (moi:after 'sample 0.08))]
      [(hello)
       (moi:with-effects (make-model taps #f #f charge #f #f)
         (moi:cancel 'sample)
         (lambda (_) (moi:close-sensor) (moi:log-line "hello")))]
      [(drag)
       (if motion? state
           (make-model taps #f #f charge #f (cons (list-ref event 3) (list-ref event 4))))]
      [(cancel drag-end)
       (if drag (make-model taps #f #f charge #f #f) state)]
      [(tap)
       (if motion? state
           (moi:with-effects (make-model (+ 1 taps) #f #t charge #f #f)
             (moi:after 'settle 0.22)
             (lambda (_)
               (moi:haptic)
               (moi:log-line (format "taps: ~a" (+ 1 taps))))))]
      [else state])))
