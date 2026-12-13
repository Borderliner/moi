(import (chezscheme) (prefix (moi) moi:) (prefix (moi ui) ui:)
        (moi storage) (day model) (day store) (day view))

(define path #f)
(define (load-day)
  (guard (e [else
             (set! path #f)
             (plan-update (make-state (today)) [tasks '()] [notice "Storage unavailable · session only"])])
    (let ([file (string-append (or (getenv "DAYBREAK_DATA")
                                   (preferences-directory "Daybreak")) "/tasks.scm")])
      (let ([s (load-tasks file (today))])
        (set! path file)
        s))))

(define (persist s next)
  (if (or (not (eq? (plan-tasks s) (plan-tasks next)))
          (not (eq? (plan-night s) (plan-night next)))
          (not (eq? (plan-sort s) (plan-sort next))))
      (guard (e [else (reduce next '(warning "Could not save · session only"))])
        (unless path (error 'daybreak "Missing data folder"))
        (store-tasks! path next)
        next)
      next))

;; Let the sky come to rest when the planner is idle. Only user actions
;; renew the animation, never a clock tick or a change in window size.
(define cycle 18)
(define (breeze s)
  (moi:with-effects
    (plan-update s [wind (+ (plan-wind s) cycle)] [awake #t] [active #f])
    (moi:after 'rest cycle)))

(define (update s event)
  (moi:event-case event
    [(start) (moi:with-effects (load-day) (moi:after 'intro .02) (moi:every 'date 45))]
    [(resume) (reduce s (list 'tick (today)))]
    [(timer key dt)
     (case key
       [(intro) (breeze (reduce s '(intro)))]
       [(rest) (if (plan-active s) (breeze s) (plan-update s [awake #f]))]
       [(date) (reduce s (list 'tick (today)))]
       [else (reduce s (list key))])]
    [(pause) s]
    [(stop) s]
    [else
     (if (plan-leaving s) s
         (let* ([next (persist s (reduce s event))]
                [exit? (and (plan-sheet s) (not (plan-sheet next)))]
                [awake? (plan-awake s)]
                [visible (if exit? (plan-update next [leaving (plan-update s [shown #f])]) next)]
                [result (if awake? (plan-update visible [active #t])
                            (plan-update visible [wind (+ (plan-wind s) cycle)] [awake #t]))])
           (moi:effects result
             [(not awake?) (moi:after 'rest cycle)]
             [(and (plan-sheet next) (not (plan-shown next))) (moi:after 'shown .02)]
             [exit? (moi:after 'closed .21)]
             [(plan-undo next) (moi:after 'timeout 5.0)]
             [(or (plan-highlight next) (plan-burst next)) (moi:after 'settled .85)]
             [(and (memq (car event) '(save toggle)) (not (plan-error next)))
              (moi:haptic-effect)])))]))

;; A windowed Windows launch has no console for the Chez banner.
(suppress-greeting #t)
(ui:run-viewport (make-state (today)) update view)
