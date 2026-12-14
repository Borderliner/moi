(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
        (moi private trace) (day model) (day view))

(define snapshot (foreign-procedure "bench_snapshot" () void))
(define (update s event)
  (case (car event)
    [(start) (m:with-effects s (m:after 'open .35))]
    [(timer)
     (case (cadr event)
       [(open)
        (stage! 'calendar)
        (m:with-effects (reduce s '(calendar)) (m:after 'shown .02) (m:after 'close .60))]
       [(shown) (plan-update s [shown #t])]
       [(close)
        (stage! 'dismiss)
        (m:with-effects (plan-update (reduce s '(back)) [leaving (plan-update s [shown #f])])
          (m:after 'closed .21) (m:after 'rest .65))]
       [(closed) (plan-update s [leaving #f])]
       [(rest) (idle!) (m:with-effects s (m:after 'still 4.0))]
       [(still)
        (stop!)
        (ui:reduce-motion? #t)
        (snapshot)
        (m:with-effects (plan-update (reduce s '(calendar)) [shown #t]) (m:after 'done .25))]
       [(done) (finish!) s]
       [else s])]
    [else s]))
(ui:run-viewport (reduce (make-state (day-key 2026 12 13)) '(intro)) update view)
