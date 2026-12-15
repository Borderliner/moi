(import (chezscheme) (prefix (moi) m:) (prefix (moi container) container/)
        (moi private trace) (day model) (day view))

(define snapshot (foreign-procedure "bench_snapshot" () void))
(define (update s event)
  (case (car event)
    [(start) (m:with-effects s (m:after 'open .35))]
    [(calendar) (stage! 'touch) (reduce s event)]
    [(timer)
     (case (cadr event)
       [(open)
        (stage! 'calendar)
        (m:with-effects (reduce s '(calendar)) (m:after 'close .60))]
       [(close)
        (stage! 'dismiss)
        (m:with-effects (reduce s '(back)) (m:after 'rest .65))]
       [(rest) (idle!) (m:with-effects s (m:after 'still 4.0))]
       [(still)
        (stop!)
        (container/reduce-motion? #t)
        (snapshot)
        (m:with-effects (reduce s '(calendar)) (m:after 'done .25))]
       [(done) (finish!) s]
       [else s])]
    [else s]))
(container/run-viewport (reduce (make-state (day-key 2026 12 13)) '(intro)) update view)
