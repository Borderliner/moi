(library (demo model)
  (export initial update model-taps model-motion? model-raised? model-charge model-reading model-drag model-theme)
  (import (chezscheme) (prefix (moi) moi:))

  (define-record-type model (fields theme taps motion? raised? charge reading drag))
  (define initial (make-model 'night 0 #f #f #f #f #f))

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
    (define theme (model-theme state))
    (define (keep taps motion? raised? charge reading drag)
      (make-model theme taps motion? raised? charge reading drag))
    (case (car event)
      [(theme)
       (make-model (case theme [(night) 'day] [(day) 'contrast] [else 'night])
                   taps motion? raised? charge reading drag)]
      [(start) (moi:with-effects state read-charge (moi:every 'battery 15))]
      [(resume) (if motion? (moi:with-effects state read-motion) state)]
      [(charge)
       (if (eqv? charge (cadr event)) state
           (keep taps motion? raised? (cadr event) reading drag))]
      [(sample)
       (if (and motion? (not (equal? reading (cadr event))))
           (keep taps motion? raised? charge (cadr event) drag)
           state)]
      [(timer)
       (case (cadr event)
         [(battery) (moi:with-effects state read-charge)]
         [(settle) (keep taps motion? #f charge reading drag)]
         [(sample) (moi:with-effects state read-motion
                     (moi:after 'sample (if reading 0.08 1.0)))]
         [else state])]
      [(motion)
       (moi:with-effects (keep taps #t #f charge #f #f)
         (lambda (_) (moi:log-line "motion"))
         read-motion (moi:after 'sample 0.08))]
      [(hello)
       (moi:with-effects (keep taps #f #f charge #f #f)
         (moi:cancel 'sample)
         (lambda (_) (moi:close-sensor) (moi:log-line "hello")))]
      [(drag)
       (if motion? state
           (keep taps #f #f charge #f (cons (list-ref event 3) (list-ref event 4))))]
      [(cancel drag-end)
       (if drag (keep taps #f #f charge #f #f) state)]
      [(tap)
       (if motion? state
           (moi:with-effects (keep (+ 1 taps) #f #t charge #f #f)
             (moi:after 'settle 0.22)
             (lambda (_)
               (moi:haptic)
               (moi:log-line (format "taps: ~a" (+ 1 taps))))))]
      [else state])))
