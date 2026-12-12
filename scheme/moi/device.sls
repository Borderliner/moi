(library (moi device)
  (export battery accelerometer close-sensor haptic)
  (import (chezscheme) (moi private native))

  (define (battery)
    (let ([p (power)]) (and (<= 0 p 100) p)))

  (define (accelerometer)
    (and (= 1 (open-sensor))
         (let* ([x (axis 0)] [y (axis 1)] [z (axis 2)]) (vector x y z)))))
