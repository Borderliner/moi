(define count 0)

(define (draw time)
  (clear #x111b25)
  (center 281 2 #x9bf1c9 "Hello, moi!")
  (center 340 2 #xeff8f6 (format "Taps  ~a" count))
  1.0)

(define (tap x y)
  (set! count (+ count 1))
  (haptic))

(run-app draw tap)
