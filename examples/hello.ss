(import (chezscheme) (prefix (moi) moi:) (demo model))

;; Edit this greeting and rebuild. Both desktop and Android use this file.
(define greeting "Hello from Chez Scheme!")
(define night #x111b25)
(define panel #x1d2c3a)
(define mint #x9bf1c9)
(define frost #xeff8f6)
(define slate #x9fb3c1)
(define amber #xffbf72)
(define (panel-box x y w h color)
  (moi:rect (+ x 6) y (- w 12) h color)
  (moi:rect (+ x 2) (+ y 2) (- w 4) (- h 4) color)
  (moi:rect x (+ y 6) w (- h 12) color))

(define (sprite x y size color rows)
  (do ([rows rows (cdr rows)] [top y (+ top size)]) ((null? rows))
    (let ([row (car rows)])
      (do ([i 0 (+ i 1)]) ((= i (string-length row)))
        (when (char=? (string-ref row i) #\#)
          (moi:rect (+ x (* i size)) top size size color))))))

(define (star x y)
  (moi:rect (- x 4) y 10 2 mint)
  (moi:rect x (- y 4) 2 10 mint))

(define (mascot raised?)
  (let ([y (if raised? 103 118)])
    (star 67 155) (star 284 125) (star 266 225)
    (moi:rect 129 256 102 5 panel)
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
    (moi:rect 132 (+ y 60) 14 6 amber)
    (moi:rect 214 (+ y 60) 14 6 amber)))

(define (greet taps raised?)
  (mascot raised?)
  (let ([split (let loop ([i (min 13 (string-length greeting))])
                 (cond [(zero? i) #f]
                       [(char=? #\space (string-ref greeting (- i 1))) i]
                       [else (loop (- i 1))]))])
    (if (and split (> (string-length greeting) 13))
        (begin (moi:center 307 3 frost (substring greeting 0 (- split 1)))
               (moi:center 344 3 mint (substring greeting split (string-length greeting))))
        (moi:center 324 (if (<= (string-length greeting) 13) 3 1) frost greeting)))
  (moi:center 422 2 frost (format "Taps  ~a" taps))
  (moi:center 461 1 slate "Tap anywhere to say hello"))

(define (sensor-screen reading)
  (moi:center 118 3 frost "Motion")
  (moi:center 165 1 slate "ACCELERATION  /  M/S^2")
  (if reading
      (do ([i 0 (+ 1 i)]) ((= i 3))
        (let* ([v (vector-ref reading i)]
               [y (+ 226 (* 84 i))]
               [length (max -142 (min 142 (exact (round (* 12 v)))))]
               [ink (vector-ref (vector mint amber frost) i)])
          (moi:text 33 y 2 ink (vector-ref '#("X" "Y" "Z") i))
          (moi:text 207 y 2 frost (format "~8,2f" v))
          (moi:rect 34 (+ y 34) 292 6 panel)
          (moi:rect (+ 180 (min 0 length)) (+ y 34) (abs length) 6 ink)
          (moi:rect 179 (+ y 30) 2 14 slate)))
      (begin (moi:center 294 2 amber "No accelerometer")
             (moi:center 333 1 slate "Unavailable on this device"))))

(define (view state)
  (define charge (model-charge state))
  (define sensors? (model-motion? state))
  (moi:clear night)
  (moi:text 25 36 2 mint "moi")
  (moi:text 262 40 1 slate (if charge (format "BAT ~a%" charge) "BAT --"))
  (moi:rect 25 72 310 2 panel)
  (panel-box 24 529 312 70 panel)
  (panel-box (if sensors? 180 30) 535 150 58 mint)
  (moi:text 65 556 2 (if sensors? slate night) "Hello")
  (moi:text 207 556 2 (if sensors? night slate) "Motion")
  (if sensors?
      (sensor-screen (model-reading state))
      (greet (model-taps state) (model-raised? state))))

(moi:run initial update view)
