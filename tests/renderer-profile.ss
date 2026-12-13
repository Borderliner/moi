(import (chezscheme) (prefix (moi) moi:) (prefix (moi ui) ui:)
        (prefix (moi canvas) c:) (prefix (moi layout) l:)
        (day model) (day view))

(define mark (foreign-procedure "moi_profile" (int) void))
(define (capture key)
  (let ([safe (c:safe-area)])
    (moi:log-line (format "SNAP ~a ~a ~a ~a ~a" key (l:x safe) (l:y safe) (l:width safe) (l:height safe)))
    (mark key)))
(define (transition n s event then)
  (mark n)
  (let ([next (reduce s event)])
    (if (plan-sheet next)
        (moi:with-effects next (moi:after 'shown .02) (moi:after then .85))
        (moi:with-effects (plan-update next [leaving (plan-update s [shown #f])])
          (moi:after 'closed .21) (moi:after then .85)))))
(define (update s event)
  (moi:event-case event
    [(start) (moi:with-effects s (moi:after 'intro .02) (moi:after 'open-calendar .95))]
    [(timer key dt)
     (case key
       [(intro) (plan-update (reduce s '(intro)) [wind 18] [awake #t])]
       [(open-calendar) (transition 0 s '(calendar) 'close-calendar)]
       [(close-calendar) (transition 1 s '(back) 'open-editor)]
       [(open-editor) (transition 2 s '(edit 3) 'close-editor)]
       [(close-editor) (transition 3 s '(back) 'finish)]
       [(finish)
        (mark 4)
        ;; Stop motion only after measurement. Let the input method finish
        ;; closing before comparing the same still on different devices.
        (ui:reduce-motion? #t)
        (moi:with-effects (plan-update s [wind 0] [awake #f]) (moi:after 'still 1.25))]
       [(still)
        (moi:with-effects (plan-update (reduce s '(calendar)) [shown #t])
          (moi:after 'calendar-shot 1.0))]
       [(calendar-shot)
        (capture 5)
        (moi:with-effects (plan-update s [active #t]) (moi:after 'editor .12))]
       [(editor)
        (moi:with-effects (plan-update (reduce s '(edit 3)) [shown #t])
          (moi:after 'editor-shot 1.5))]
       [(editor-shot)
        (capture 6)
        (moi:with-effects (plan-update s [active #f]) (moi:after 'done .12))]
       [(done) (mark 7) s]
       [else (reduce s (list key))])]
    [else s]))
(suppress-greeting #t)
(ui:run-viewport (make-state (day-key 2026 12 13)) update view)
