(library (moi private scroll)
  (export make-lane limit position momentum resize reflow moving? jump! wheel! settle! grab! drag! release! advance!)
  (import (chezscheme))

  ;; Positions are logical units, velocities are logical units/second. A
  ;; lane belongs to a mounted viewport. Descriptions never own input state.
  (define-record-type (lane lane* lane?)
    (fields limit (mutable position) (mutable speed) (mutable grab)
            (mutable last) (mutable time) (mutable estimate) (mutable goal)))
  (define position lane-position)
  (define limit lane-limit)
  (define (clamp x low high) (max low (min x high)))
  (define (make-lane end)
    (lane* end 0 0 #f 0 0 0 #f))
  (define (jump! a x)
    (lane-position-set! a (clamp x 0 (limit a)))
    (lane-goal-set! a #f)
    (lane-speed-set! a 0)
    (lane-grab-set! a #f))
  (define (settle! a) (jump! a (position a)))
  (define (momentum a)
    (if (< 0 (position a) (limit a)) (lane-speed a) 0))
  (define (resize a end)
    (cond [(not a) (make-lane end)]
          [(= (limit a) end) a]
          [else (lane* end (clamp (position a) 0 end) 0 #f 0 0 0 #f)]))
  ;; A measurement above the visible row moves the coordinate system.
  ;; Shift the grab and wheel target along with the viewport, preserving speed.
  (define (reflow a end shift)
    (define (translate x) (and x (+ x shift)))
    (let ([x (translate (position a))] [goal (translate (lane-goal a))])
      (if (and (= end (limit a)) (zero? shift)) a
          (lane* end (if (lane-grab a) x (clamp x 0 end)) (lane-speed a)
                 (translate (lane-grab a)) (lane-last a) (lane-time a) (lane-estimate a)
                 (and goal (clamp goal 0 end))))))
  (define (moving? a)
    (and (not (lane-grab a))
         (or (number? (lane-goal a)) (not (zero? (lane-speed a)))
             (< (position a) 0) (> (position a) (limit a)))))

  ;; Preserve every notch in a burst, but discard unfinished travel as
  ;; soon as the user reverses. Give feedback in the input frame itself.
  (define (wheel! a amount)
    (let* ([x (position a)] [target (lane-goal a)]
           [from (if (and target (positive? (* amount (- target x)))) target x)]
           [goal (clamp (+ from amount) 0 (limit a))])
      (jump! a (+ x (* .18 (- goal x))))
      (unless (= goal (position a)) (lane-goal-set! a goal))))

  ;; A grab interrupts a fling immediately. Retain the pointer origin so
  ;; crossing an edge and returning to it does not accumulate drag error.
  (define (grab! a coordinate time)
    (lane-goal-set! a #f)
    (lane-speed-set! a 0)
    (let* ([edge (clamp (position a) 0 (limit a))]
           [d (- (position a) edge)])
      (lane-grab-set! a (+ edge coordinate (/ (* 2 d) (max .01 (- 1 (/ (abs d) 96.0)))))))
    (lane-last-set! a coordinate)
    (lane-time-set! a time)
    (lane-estimate-set! a 0))
  (define (drag! a coordinate time reduced?)
    (when (lane-grab a)
      (let* ([x (- (lane-grab a) coordinate)]
             [edge (clamp x 0 (limit a))]
             [excess (- x edge)]
             [dt (- time (lane-time a))])
        (lane-position-set! a
          (if reduced? edge (+ edge (/ excess (+ 2.0 (/ (abs excess) 96.0))))))
        (when (and (> dt .001) (not (= coordinate (lane-last a))))
          (let* ([instant (clamp (/ (- (lane-last a) coordinate) dt) -6000 6000)]
                 [weight (if (or (> dt .1) (zero? (lane-estimate a))) 1.0
                             (- 1 (exp (* -33 dt))))])
            (lane-estimate-set! a (+ (* weight instant) (* (- 1 weight) (lane-estimate a))))
            (lane-last-set! a coordinate)
            (lane-time-set! a time))))))
  ;; Slow drags stay precise. Faster flicks gain distance, and a second
  ;; deliberate flick in the same direction can carry some residual speed.
  (define (launch-speed v prior)
    (let* ([gain (clamp (/ (- (abs v) 400.0) 2200.0) 0.0 1.0)]
           [carry (if (positive? (* v prior)) (* .65 gain prior) 0)])
      (clamp (+ (* v (+ .8 gain)) carry) -9600 9600)))
  (define release!
    (case-lambda
      [(a time reduced?) (release! a time reduced? 0)]
      [(a time reduced? prior)
       (let ([v (lane-estimate a)])
         (lane-grab-set! a #f)
         (if reduced? (settle! a)
             (lane-speed-set! a
               (if (and (< (- time (lane-time a)) .09) (>= (abs v) 45)
                        (<= 0 (position a) (limit a)))
                   (launch-speed v prior) 0))))]))

  ;; Solve the two phases analytically. Split the frame at the exact edge
  ;; crossing and carry the residual velocity into a critically damped spring.
  (define friction 3.8)
  (define omega 18.0)
  (define (bounce! a edge offset speed dt)
    (let* ([c (+ speed (* omega offset))]
           [d (exp (* (- omega) dt))]
           [x (* (+ offset (* c dt)) d)]
           [v (* (- speed (* omega c dt)) d)])
      (if (and (< (abs v) 1) (< (abs x) .1))
          (jump! a edge)
          (begin (lane-position-set! a (+ edge x)) (lane-speed-set! a v)))))
  (define (advance! a dt)
    (when (and (positive? dt) (moving? a))
      (let* ([x (position a)] [v (lane-speed a)] [end (limit a)]
             [speed (* v (exp (* (- friction) dt)))]
             [next (+ x (/ (- v speed) friction))])
        (cond
          [(lane-goal a)
           (let* ([goal (lane-goal a)] [left (* (- goal x) (exp (* -26.0 dt)))])
             (if (< (abs left) .25) (jump! a goal)
                 (lane-position-set! a (- goal left))))]
          [(< x 0) (bounce! a 0 x v dt)]
          [(> x end) (bounce! a end (- x end) v dt)]
          [(or (< next 0) (> next end))
           (let* ([edge (if (< next 0) 0 end)]
                  [impact (- v (* friction (- edge x)))]
                  [hit (/ (log (/ v impact)) friction)])
             ;; Keep a fast fling within the same elastic range as a drag.
             (bounce! a edge 0 (clamp impact -4400 4400) (max 0 (- dt hit))))]
          [(< (abs speed) 2) (jump! a (+ x (/ v friction)))]
          [else (lane-position-set! a next) (lane-speed-set! a speed)])))))
