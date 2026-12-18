(import (chezscheme) (only (moi test) expect) (prefix (moi) m:) (prefix (moi diagnostics) d:))
(define previous (d:last-failure))
(define (update s e)
  (cond [(not previous)
         (if (eq? (car e) 'start)
             (m:with-effects s (m:dispatch '(fixture "event-secret")))
             (error 'private "message-secret"))]
        [(eq? (car e) 'start)
         (d:clear-failure!)
         (expect (not (d:last-failure)))
         (call-with-output-file "result.txt" (lambda (p) (display previous p)))
         1]
        [else (+ 1 s)]))
(m:run 0 update (lambda (s) (m:clear #x111b25)))
