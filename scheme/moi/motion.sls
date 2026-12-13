(library (moi motion)
  (export spring tween curve? at retarget advance finish moving? value target velocity marquee-offset)
  (import (chezscheme))

  (define-record-type curve (fields kind rate damping))
  (define-record-type track
    (fields value velocity target origin speed elapsed curve))
  (define value track-value)
  (define velocity track-velocity)
  (define target track-target)
  (define (moving? t) (and (track-curve t) #t))

  (define (number who x)
    (unless (and (real? x) (finite? (inexact x)))
      (error who "expected a finite real number" x))
    (inexact x))

  ;; Ease into a constant reading speed, then rest at each end. A short
  ;; label still takes at least 1.2 seconds to cross its overflow.
  (define marquee-offset
    (case-lambda
      [(overflow seconds) (marquee-offset overflow seconds 43 1.45)]
      [(overflow seconds speed hold)
       (let ([width (number 'marquee-offset overflow)] [time (number 'marquee-offset seconds)]
             [rate (number 'marquee-offset speed)] [pause (number 'marquee-offset hold)])
         (unless (and (>= time 0) (> rate 0) (>= pause 0))
           (error 'marquee-offset "expected nonnegative times and positive speed"))
         (if (<= width 0) 0
             (let* ([ramp .35] [travel (max 1.2 (+ ramp (/ width rate)))]
                    [half (+ pause travel)] [cycle (* 2 half)]
                    [phase (- time (* cycle (floor (/ time cycle))))]
                    [return? (>= phase half)]
                    [t (max 0 (- phase (if return? half 0) pause))]
                    [remaining (- travel t)] [span (- travel ramp)]
                    [distance (cond [(< t ramp) (/ (* t t) (* 2 ramp))]
                                    [(< remaining ramp) (- span (/ (* remaining remaining) (* 2 ramp)))]
                                    [else (- t (* .5 ramp))])]
                    [x (* width (min 1 (max 0 (/ distance span))))])
               (if return? (- width x) x))))]))

  (define spring
    (case-lambda
      [() (spring 3 .75)]
      [(hz damping)
       (let ([hz (number 'spring hz)] [d (number 'spring damping)])
         (unless (and (<= .001 hz 1000) (<= .001 d 100))
           (error 'spring "expected .001–1000 Hz and a damping ratio of .001–100" hz d))
         (make-curve 'spring (* 2 (acos -1.0) hz) d))]))

  (define tween
    (case-lambda
      [(seconds) (tween seconds 'ease-in-out)]
      [(seconds kind)
       (let ([duration (number 'tween seconds)])
         (unless (and (>= duration 0) (memq kind '(linear ease-in ease-out ease-in-out)))
           (error 'tween "expected a nonnegative duration and a supported easing" seconds kind))
         (make-curve kind duration #f))]))

  (define (at x)
    (let ([x (number 'at x)]) (make-track x 0.0 x x 0.0 0.0 #f)))
  (define (finish t) (if (moving? t) (at (target t)) t))
  (define (same-curve? a b)
    (and a (eq? (curve-kind a) (curve-kind b)) (= (curve-rate a) (curve-rate b))
         (eqv? (curve-damping a) (curve-damping b))))

  (define retarget
    (case-lambda
      [(t goal curve) (retarget t goal curve #f)]
      [(t goal curve speed)
       (let* ([goal (number 'retarget goal)]
              [v (if speed (number 'retarget speed) (velocity t))])
         (cond
           [(not curve) (at goal)]
           [(not (curve? curve)) (error 'retarget "expected a curve or #f" curve)]
           [(and (not speed) (= goal (target t)) (same-curve? (track-curve t) curve)) t]
           [(or (zero? (curve-rate curve))
                (and (= goal (value t)) (or (zero? v) (not (curve-damping curve)))))
            (at goal)]
           [else
            (let ([v (if (curve-damping curve) v 0.0)])
              (make-track (value t) v goal (value t) v 0.0 curve))]))]))

  (define (sample t x v time)
    (make-track x v (target t) (track-origin t) (track-speed t) time (track-curve t)))

  (define (interpolate t time kind duration)
    (if (>= time duration) (finish t)
        (let* ([u (/ time duration)] [r (- 1 u)] [distance (- (target t) (track-origin t))])
          (let-values ([(progress slope)
                        (case kind
                          [(linear) (values u 1)]
                          [(ease-in) (values (* u u) (* 2 u))]
                          [(ease-out) (values (* u (- 2 u)) (* 2 r))]
                          [else (values (* u u (- 3 (* 2 u))) (* 6 u r))])])
            (sample t (+ (track-origin t) (* progress distance))
                      (/ (* slope distance) duration) time)))))

  ;; Evaluate the damped oscillator from its initial conditions. Skipped
  ;; frames cost one sample. The overdamped case uses two decaying roots.
  (define (oscillate t time w d)
    (let* ([x (- (track-origin t) (target t))] [v (track-speed t)]
           [a (* w d)] [b (* w (sqrt (abs (- 1 (* d d)))))]
           [slow (if (> d 1) (/ (* w w) (+ a b)) a)])
      (if (> (* slow time) 750) (finish t)
          (let-values ([(c s)
                        (cond
                          [(< d 1)
                           (let ([e (exp (* (- a) time))])
                             (values (* e (cos (* b time))) (* e (/ (sin (* b time)) b))))]
                          [(> d 1)
                           (let ([p (exp (* (- slow) time))] [q (exp (* (- (+ a b)) time))])
                             (values (* .5 (+ p q)) (/ (- p q) (* 2 b))))]
                          [else (let ([e (exp (* (- a) time))]) (values e (* time e)))])])
            (let ([offset (+ (* x c) (* (+ v (* a x)) s))]
                  [speed (- (* v c) (* (+ (* a v) (* w w x)) s))])
              (if (and (< (abs offset) .0001) (< (abs speed) .001))
                  (finish t)
                  (sample t (+ (target t) offset) speed time)))))))

  (define (advance t seconds)
    (let ([dt (number 'advance seconds)] [curve (track-curve t)])
      (when (< dt 0) (error 'advance "expected a nonnegative interval" seconds))
      (if (or (not curve) (zero? dt)) t
          (let ([time (+ (track-elapsed t) dt)] [rate (curve-rate curve)])
            (if (curve-damping curve)
                (oscillate t time rate (curve-damping curve))
                (interpolate t time (curve-kind curve) rate)))))))
