;; An in-memory rehearsal planner. The same layout adapts to a phone or
;; a wide desktop, with the schedule controls mounted across resizes.
(import (chezscheme) (moi state) (prefix (moi ui) ui:)
        (prefix (moi controls) ctl:) (prefix (moi layout) l:) (prefix (moi theme) t:))

(define rooms '((loft . "Loft") (hall . "Hall") (garden . "Garden") (stage . "Stage")))
(define (today)
  (let ([d (current-date)]) (list (date-year d) (date-month d) (date-day d))))
(define-model plan [page 'schedule] [room 'loft] [day (today)] [start 570]
                   [expanded? #f] [panel #f] [undo #f] [notice #f])

(define (update m event)
  (event-case event
    [(day v) (plan-update m [day v])]
    [(time v) (plan-update m [start v])]
    [(toggle) (plan-update m [expanded? (not (plan-expanded? m))])]
    [(room v)
     (with-effects
       (plan-update m [room v] [expanded? #f] [page 'schedule]
         [undo (and (not (eq? v (plan-room m))) (plan-room m))]
         [notice (string-append "Room · " (cdr (assq v rooms)))])
       (after 'dismiss 8))]
    [(undo)
     (with-effects
       (plan-update m [room (or (plan-undo m) (plan-room m))] [undo #f] [notice "Restored"])
       (after 'dismiss 2))]
    [(timer key elapsed)
     (if (eq? key 'dismiss) (plan-update m [undo #f] [notice #f]) m)]
    [(tab v) (plan-update m [page v] [expanded? #f])]
    [(panel v) (plan-update m [panel v] [expanded? #f])]
    [(reset) (make-plan)]
    [else m]))

(define (schedule m width)
  (define day
    (ctl:card 'calendar 8
      (ctl:date-picker 'date "Rehearsal" (plan-day m) (lambda (d) (list 'day d)) 1)))
  (define slot
    (ctl:card 'slot 12
      (ui:column 'form 8 'center
        (ctl:time-picker 'clock "Start" (plan-start m) (lambda (t) (list 'time t)))
        (ui:size #f (if (plan-expanded? m) 160 52)
          (ctl:dropdown 'room "Room" rooms (plan-room m) (plan-expanded? m)
            '(toggle) (lambda (room) (list 'room room))))
        (ctl:tooltip "Check your room and time"
          (ui:selected #t (ui:button 'review "Review plan" '(panel details)))))))
  (let ([height 420])
    (ui:size #f (if (< width 640) (+ 12 (* 2 height)) height)
      (ctl:split-view 'planner width 640 12 day slot))))

(define (room-grid m width)
  (ctl:grid 'rooms width 146 104 8
    (map (lambda (room)
           (ui:size #f #f
             (ui:selected (eq? (plan-room m) (car room))
               (ui:button (car room) (cdr room) (list 'room (car room))))))
         rooms)))

(define (view m screen safe)
  ;; Reserve the safe area for controls. Overlay fills and scrims can extend
  ;; under the system bars and into the side gesture margins.
  (define top (max 12 (l:y safe)))
  (define bottom (max 12 (- (l:height screen) (l:y safe) (l:height safe))))
  (define edge (max 12 (l:x safe) (- (l:width screen) (l:x safe) (l:width safe))))
  (define width (max 0 (- (l:width screen) (* 2 edge))))
  (define height (max 0 (- (l:height screen) top bottom)))
  (define close '(panel #f))
  (define (show? id) (eq? id (plan-panel m)))
  (define base
    (ui:with ([ui:offset edge top] [ui:size width height])
      (ui:column 'page 8 'center
        (ui:size #f 52
          (ui:row 'head 8 'center
            (ui:type-style 'display (ui:label 'brand "Studio"))
            (ui:size 96 #f (ui:button 'menu "Menu" '(panel menu)))))
        (apply ui:stack 'body 'center 'end
          (ui:scroll-view (plan-page m) 'vertical
            (if (eq? (plan-page m) 'rooms) (room-grid m width) (schedule m width)))
          (cond [(plan-undo m) (list (ctl:snackbar 'undo (plan-notice m) "Undo" '(undo)))]
                [(plan-notice m) (list (ctl:toast 'notice (plan-notice m)))]
                [else '()]))
        (ctl:navigation-bar 'nav '((schedule . "Schedule") (rooms . "Rooms"))
          (plan-page m) (lambda (tab) (list 'tab tab))))))
  (define menu
    (and (show? 'menu)
      (ui:size (min (+ 232 edge) (l:width screen)) #f
        (ctl:card 'menu edge
          (ui:column 'items 8 'center
            (ui:size #f (max 0 (- top edge)) (ui:spacer 'status))
            (ui:type-style 'title (ui:label 'brand "Studio"))
            (ui:button 'review "Review plan" '(panel details))
            (ui:button 'reset "Reset plan" '(panel confirm))
            (ui:button 'close "Close menu" close))))))
  (define confirm
    (and (show? 'confirm)
      (ui:size 300 200
        (ctl:card 'confirm
          (ui:column 'actions 8 'center
            (ui:label 'text "Reset this rehearsal?")
            (ui:autofocus (ui:button 'cancel "Keep plan" close))
            (ui:button 'reset "Reset" '(reset)))))))
  (define details
    (and (show? 'details)
      (ui:size #f (+ 200 bottom)
        (ui:stack 'details 'center 'start
          (ui:offset 0 20 (ctl:card 'surface (ui:spacer 'fill)))
          (ui:with ([ui:size width 178] [ui:offset 0 30])
            (ui:column 'summary 6 'center
              (ui:type-style 'title (ui:label 'room (cdr (assq (plan-room m) rooms))))
              (ui:label 'day (apply format "~d-~2,'0d-~2,'0d" (plan-day m)))
              (ui:label 'start (format "~2,'0d:~2,'0d" (div (plan-start m) 60) (mod (plan-start m) 60)))
              (ui:button 'close "Done" close)))))))
  (ui:system-bars! #t #t)
  (ui:themed t:day
    (ctl:dialog 'prompt
      (ctl:bottom-sheet 'review (ctl:drawer 'drawer base menu close 'left) details close)
      confirm close)))

(ui:run-viewport (make-plan) update view)
