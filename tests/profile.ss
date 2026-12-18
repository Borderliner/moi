(import (chezscheme) (prefix (moi) m:) (prefix (moi view) view/))
(define (update n event)
  (case (car event)
    [(start) (m:with-effects 0 (m:every 'step .025))]
    [(timer)
     (when (= n 3) (collect))
     (if (= n 39) (m:with-effects 40 (m:cancel 'step)) (+ 1 n))]
    [else n]))
(define (screen n)
  (view/column 'root 0 'center
    (view/memo 'fixed 0 (lambda () (view/label 'secret "private fixture title")))
    (view/label 'count (number->string n))))
(view/run 0 update screen)
