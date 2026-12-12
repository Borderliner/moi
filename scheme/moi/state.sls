(library (moi state)
  (export with-effects dispatch after every cancel)
  (import (chezscheme) (only (moi private timers) after every cancel))

  ;; This library has no SDL dependency. Tests can call update directly.
  (define (with-effects model . effects) (values model effects))
  (define (dispatch message) (lambda (send!) (send! message))))
