(library (moi device)
  (export battery accelerometer gyroscope close-sensor haptic)
  (import (chezscheme) (moi private native))

  (define (battery)
    (let ([p (power)]) (and (<= 0 p 100) p)))

  (define (sample open axis)
    (and (= 1 (open))
         (let* ([x (axis 0)] [y (axis 1)] [z (axis 2)]) (vector x y z))))
  (define (accelerometer) (sample open-sensor axis))
  (define (gyroscope) (sample open-gyro gyro-axis)))
