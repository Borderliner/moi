(library (app model)
  (export initial update)
  (import (chezscheme) (prefix (moi state) moi:))

  (define initial 0)
  (define (update count event)
    (moi:event-case event
      [(increment) (+ count 1)]
      [(reset) 0]
      [else count])))
