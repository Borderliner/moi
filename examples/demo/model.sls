(library (demo model)
  (export initial update model-taps model-motion? model-raised? model-charge model-reading model-drag model-theme)
  (import (chezscheme) (prefix (moi) moi:))

  (moi:define-model model
    [theme 'night] [taps 0] [motion? #f] [raised? #f]
    [charge #f] [reading #f] [drag #f])
  (define initial (make-model))

  (define (read-charge send!)
    (send! (list 'charge (moi:battery))))
  (define (read-motion send!)
    (send! (list 'sample (moi:accelerometer))))

  (define (update state event)
    (define taps (model-taps state))
    (define motion? (model-motion? state))
    (define reading (model-reading state))
    (define (release)
      (if (model-drag state) (model-update state [drag #f] [raised? #f]) state))
    (moi:event-case event
      [(theme)
       (model-update state
         [theme (case (model-theme state) [(night) 'day] [(day) 'contrast] [else 'night])])]
      [(start) (moi:with-effects state read-charge (moi:every 'battery 15))]
      [(resume) (moi:effects state [motion? read-motion])]
      [(charge value)
       (if (eqv? (model-charge state) value) state (model-update state [charge value]))]
      [(sample value)
       (if (and motion? (not (equal? reading value)))
           (model-update state [reading value]) state)]
      [(timer key dt)
       (case key
         [(battery) (moi:with-effects state read-charge)]
         [(settle) (model-update state [raised? #f])]
         [(sample) (moi:with-effects state read-motion
                     (moi:after 'sample (if reading 0.08 1.0)))]
         [else state])]
      [(motion)
       (moi:with-effects (model-update state [motion? #t] [raised? #f] [reading #f] [drag #f])
         (lambda (_) (moi:log-line "motion"))
         read-motion (moi:after 'sample 0.08))]
      [(hello)
       (moi:with-effects (model-update state [motion? #f] [raised? #f] [reading #f] [drag #f])
         (moi:cancel 'sample)
         (lambda (_) (moi:close-sensor) (moi:log-line "hello")))]
      [(drag x y dx dy)
       (if motion? state (model-update state [raised? #f] [drag (cons dx dy)]))]
      [(cancel) (release)]
      [(drag-end x y dx dy) (release)]
      [(tap)
       (if motion? state
           (moi:with-effects (model-update state [taps (+ 1 taps)] [raised? #t] [drag #f])
             (moi:after 'settle 0.22)
             (moi:haptic-effect)
             (lambda (_) (moi:log-line (format "taps: ~a" (+ 1 taps))))))]
      [else state])))
