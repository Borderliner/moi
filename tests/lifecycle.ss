(import (chezscheme) (prefix (moi) m:) (prefix (moi system) system/))
(define (update state event)
  (case (car event)
    [(start)
     (assert (system/supports? 'keep-awake))
     (assert (system/keep-awake! 'reader #t))
     (assert (system/keep-awake! 'reader #t))
     (assert (system/keep-awake! 'timer #t))
     (assert (system/keep-awake! 'reader #f))
     (m:log-line "AWAKE remaining owner")
     (if (eq? (system/platform) 'android) state (m:with-effects state (m:after 'step .25)))]
    [(tap timer)
     (if (zero? state)
         (begin
           (assert (system/keep-awake! 'timer #f))
           (m:log-line "AWAKE released")
           (if (eq? (system/platform) 'android) 1 (m:with-effects 1 (m:after 'step .1))))
         (begin
           (assert (system/keep-awake! 'late #t))
           (assert (m:request-quit!))
           (assert (m:request-quit!))
           2))]
    [(stop)
     (assert (= state 2))
     (m:log-line "AWAKE orderly stop")
     state]
    [else state]))
(m:run 0 update (lambda (state) (m:clear #x202f44)))
