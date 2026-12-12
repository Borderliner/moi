(library (app model)
  (export initial update)
  (import (chezscheme))

  (define initial 0)
  (define (update count event)
    (case (car event)
      [(increment) (+ count 1)]
      [(reset) 0]
      [else count])))
