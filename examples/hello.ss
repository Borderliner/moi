;; Edit this greeting and rebuild. Both desktop and Android use this file.
(define greeting "Hello from Chez Scheme!")
(define night #x111b25)
(define panel #x1d2c3a)
(define mint #x9bf1c9)
(define frost #xeff8f6)
(define ash #x9fb3c1)
(define amber #xffbf72)
(define taps 0)
(define sensors? #f)
(define charge #f)
(define refresh-at -1.0)
(define last-tap -1.0)

(define (box x y w h color)
  (rect (+ x 6) y (- w 12) h color)
  (rect (+ x 2) (+ y 2) (- w 4) (- h 4) color)
  (rect x (+ y 6) w (- h 12) color))

(define (sprite x y size color rows)
  (do ([rows rows (cdr rows)] [top y (+ top size)]) ((null? rows))
    (let ([row (car rows)])
      (do ([i 0 (+ i 1)]) ((= i (string-length row)))
        (when (char=? (string-ref row i) #\#)
          (rect (+ x (* i size)) top size size color))))))

(define (star x y)
  (rect (- x 4) y 10 2 mint)
  (rect x (- y 4) 2 10 mint))

(define (mascot raised?)
  (let ([y (if raised? 103 118)])
    (star 67 155) (star 284 125) (star 266 225)
    (rect 129 256 102 5 panel)
    (sprite 108 y 8 mint
      '("    ##      ##    "
        "     ##    ##     "
        "    ##########    "
        "   ############   "
        "  ##############  "
        "  ###  ####  ###  "
        "  ###  ####  ###  "
        "  ##############  "
        " ######    ###### "
        " ################ "
        "## ############ ##"
        "##  ##########  ##"
        "    ###    ###    "
        "   ###      ###   "))
    (rect 132 (+ y 60) 14 6 amber)
    (rect 214 (+ y 60) 14 6 amber)))

(define (greet now)
  (mascot (< (- now last-tap) 0.22))
  (let ([split (let loop ([i (min 13 (string-length greeting))])
                 (cond [(zero? i) #f]
                       [(char=? #\space (string-ref greeting (- i 1))) i]
                       [else (loop (- i 1))]))])
    (if (and split (> (string-length greeting) 13))
        (begin (center 307 3 frost (substring greeting 0 (- split 1)))
               (center 344 3 mint (substring greeting split (string-length greeting))))
        (center 324 (if (<= (string-length greeting) 13) 3 1) frost greeting)))
  (center 422 2 frost (format "Taps  ~a" taps))
  (center 461 1 ash "Tap anywhere to say hello")
  (if (< (- now last-tap) 0.22) 0.22 1.0))

(define (sensor-screen)
  (center 118 3 frost "Motion")
  (center 165 1 ash "ACCELERATION  /  M/S^2")
  (let ([reading (accelerometer)])
    (if reading
        (do ([i 0 (+ 1 i)]) ((= i 3))
          (let* ([v (vector-ref reading i)]
                 [y (+ 226 (* 84 i))]
                 [length (max -142 (min 142 (exact (round (* 12 v)))))]
                 [ink (vector-ref (vector mint amber frost) i)])
            (text 33 y 2 ink (vector-ref '#("X" "Y" "Z") i))
            (text 207 y 2 frost (format "~8,2f" v))
            (rect 34 (+ y 34) 292 6 panel)
            (rect (+ 180 (min 0 length)) (+ y 34) (abs length) 6 ink)
            (rect 179 (+ y 30) 2 14 ash)))
        (begin (center 294 2 amber "No accelerometer")
               (center 333 1 ash "Unavailable on this device")))
    (if reading 0.08 1.0)))

(define (draw now)
  (when (>= now refresh-at)
    (set! charge (battery))
    (set! refresh-at (+ now 15.0)))
  (clear night)
  (text 25 36 2 mint "moi")
  (text 262 40 1 ash (if charge (format "BAT ~a%" charge) "BAT --"))
  (rect 25 72 310 2 panel)
  (box 24 529 312 70 panel)
  (box (if sensors? 180 30) 535 150 58 mint)
  (text 65 556 2 (if sensors? ash night) "Hello")
  (text 207 556 2 (if sensors? night ash) "Motion")
  (if sensors? (sensor-screen) (greet now)))

(define (tap x y)
  (cond [(and (<= 24 x 335) (<= 529 y 598))
         (set! sensors? (>= x 180))
         (unless sensors? (close-sensor))
         (log-line (if sensors? "motion" "hello"))]
        [(not sensors?)
         (set! taps (+ taps 1))
         (set! last-tap (seconds))
         (haptic)
         (log-line (format "taps: ~a" taps))]))

(run-app draw tap)
