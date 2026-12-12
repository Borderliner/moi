(library (app model)
  (export initial update)
  (import (chezscheme))

  (define initial 0)
  (define (update count event)
    (case (car event)
      [(tap) (+ count 1)]
      [else count])))
