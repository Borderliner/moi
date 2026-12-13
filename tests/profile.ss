(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:))
(define (update n event)
  (case (car event)
    [(start) (m:with-effects 0 (m:every 'step .025))]
    [(timer)
     (when (= n 3) (collect))
     (if (= n 39) (m:with-effects 40 (m:cancel 'step)) (+ 1 n))]
    [else n]))
(define (screen n)
  (ui:column 'root 0 'center
    (ui:memo 'fixed 0 (lambda () (ui:label 'secret "private fixture title")))
    (ui:label 'count (number->string n))))
(ui:run 0 update screen)
