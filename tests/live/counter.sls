(library (counter)
  (export make-counter counter-count update badge)
  (import (chezscheme) (prefix (moi state) moi:) (prefix (moi reactive) r:))
  (define badge (r:signal "" 'badge))
  (moi:define-model counter [count 0])
  (define (update state event)
    (moi:event-case event
      [(increment) (counter-update state [count (+ (counter-count state) 1)])]
      [else state])))
