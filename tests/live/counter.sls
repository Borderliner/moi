(library (counter)
  (export make-counter counter-count update)
  (import (chezscheme) (prefix (moi state) moi:))
  (moi:define-model counter [count 0])
  (define (update state event)
    (moi:event-case event
      [(increment) (counter-update state [count (+ (counter-count state) 1)])]
      [else state])))
