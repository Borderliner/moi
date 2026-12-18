(import (chezscheme) (only (moi test) expect) (prefix (moi) m:) (prefix (moi system) system/))
(define (update state event)
  (case (car event)
    [(start)
     (expect (system/supports? 'keep-awake))
     (expect (system/keep-awake! 'reader #t))
     (expect (system/keep-awake! 'reader #t))
     (expect (system/keep-awake! 'timer #t))
     (expect (system/keep-awake! 'reader #f))
     (m:log-line "AWAKE remaining owner")
     (if (eq? (system/platform) 'android) state (m:with-effects state (m:after 'step .25)))]
    [(tap timer)
     (if (zero? state)
         (begin
           (expect (system/keep-awake! 'timer #f))
           (m:log-line "AWAKE released")
           (if (eq? (system/platform) 'android) 1 (m:with-effects 1 (m:after 'step .1))))
         (begin
           (expect (system/keep-awake! 'late #t))
           (expect (m:request-quit!))
           (expect (m:request-quit!))
           2))]
    [(stop)
     (expect (= state 2))
     (m:log-line "AWAKE orderly stop")
     state]
    [else state]))
(m:run 0 update (lambda (state) (m:clear #x202f44)))
