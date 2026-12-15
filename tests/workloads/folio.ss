(import (chezscheme) (prefix (moi) m:) (prefix (moi container) container/)
        (moi private trace) (bench scroll) (folio model) (folio view))

(define notes-data
  (map (lambda (n) (vector (+ n 1) "Travel" (format "Notebook ~a" n)
                     (if (zero? (modulo n 10)) "A quiet walk around Yazd."
                         "A morning on the road through the mountains.")))
       (iota 500)))
(define queries '("y" "ya" "yaz" "yazd" "Yaz" "Y" "" "road" "walk" "Yazd"))
(define (update m event)
  (case (car event)
    [(start) (m:with-effects m (m:after 'scroll .40))]
    [(timer)
     (case (cadr event)
       [(scroll)
        (when (zero? (offset)) (stage! 'scroll))
        (offset (+ (offset) 35))
        (m:with-effects (loaded notes-data #f)
          (if (< (offset) 2100) (m:after 'scroll .001) (m:after 'tab .02)))]
       [(tab)
        (stage! 'tab)
        (m:with-effects (change m '(navigation 1 tab search)) (m:after 'type .5))]
       [(type)
        (stage! 'search)
        (let ([next (change m (list 'search (car queries)))])
          (set! queries (cdr queries))
          (m:with-effects next (if (pair? queries) (m:after 'type .09) (m:after 'done .35))))]
       [(done) (finish!) m]
       [else m])]
    [else m]))
(container/run-viewport (loaded notes-data #f) update view)
