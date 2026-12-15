(import (chezscheme) (prefix (moi) m:) (prefix (moi container) container/))
(define (update n event)
  (case (car event)
    [(start) (m:with-effects 0 (m:every 'step .025))]
    [(timer)
     (when (= n 3) (collect))
     (if (= n 39) (m:with-effects 40 (m:cancel 'step)) (+ 1 n))]
    [else n]))
(define (screen n)
  (container/column 'root 0 'center
    (container/memo 'fixed 0 (lambda () (container/label 'secret "private fixture title")))
    (container/label 'count (number->string n))))
(container/run 0 update screen)
