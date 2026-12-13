(library (day sheets)
  (export sheets)
  (import (chezscheme) (only (moi state) event-case) (day model) (day art) (prefix (moi canvas) c:)
          (prefix (moi ui) ui:) (prefix (moi motion) m:))

  (define (panel-header name w h)
    (at 0 0 w h
      (ui:stack 'head 'start 'start
        (layer 'heading
          (lambda (tree node w h n)
            (when (> h 56)
              (tile (- (half w) 18) 10 36 4 2 (mix (line n) (muted n) .22)))
            (text 22 (+ (half h) (if (> h 56) 6 0)) name (if (> h 56) 29 24) serif (ink n))))
        (at (- w 57) (max 0 (- (half h) 18)) 44 43
          (tap 'close "Close" '(back)
            (lambda (tree node w h n)
              (dot 22 21 15 (feedback tree node (line n) (ink n)))
              (close 22 21 (ink n))))))))

  (define (day-picker s w h)
    (let* ([first (plan-month s)] [dt (civil first)]
           [current (if (plan-draft s) (due (plan-draft s)) (plan-day s))]
           [today (plan-today s)] [marked (map due (plan-tasks s))]
           [cw (/ (- w 30) 7)] [ch (max 4 (/ (- h 118) 6))]
           [sunday (- first (date-week-day dt))])
      (define (month-button before?)
        (at (- w (if before? 104 60)) 4 44 44
          (tap (if before? 'prev 'next) (if before? "Previous month" "Next month")
            (list 'month (if before? -1 1))
            (lambda (tree node w h n)
              (dot 22 22 17 (feedback tree node (line n) (ink n)))
              (chevron 22 22 (if before? (half pi) (- (half pi))) 4.5 (ink n))))))
      (define (day-cell i)
        (let* ([day (+ sunday i)] [d (civil day)] [str (number->string (date-day d))]
               [active (= day current)] [here (= day today)] [has (memv day marked)])
          (at (+ 15 (* (mod i 7) cw)) (+ 78 (* (div i 7) ch)) cw ch
            (ui:selected active
              (tap i (date-label day) (list 'date day)
                (lambda (tree node w h n)
                  (let* ([x (half w)] [y (- (half h) 1)] [r (- (half (min w h)) 1)]
                         [col (cond [active (inverse n)] [here (accent n)]
                                    [(= (date-month dt) (date-month d)) (ink n)]
                                    [else (mix (muted n) (paper n) .43)])])
                    (let ([bg (feedback tree node (if active (action n) (paper n))
                                        (if active (inverse n) (ink n)))])
                      (cond [(and here (not active)) (ring x y r 1 (accent n) bg)]
                            [(not (= bg (paper n))) (dot x y r bg)]))
                    (center x (- y 1) str (min 14 (* .45 h)) (if active bold medium) col)
                    (when has (dot x (+ y (* .64 r)) 1.65 (if active col (accent n)))))))))))
      (apply ui:stack 'dates 'start 'start
        (layer 'month (lambda (tree node w h n)
          (text 21 26 (month-label first) 23 serif (ink n))
          (for-each (lambda (i label)
                      (center (+ 15 (* (+ i .5) cw)) 61 label 12 bold (muted n)))
                    (iota 7) '("Su" "Mo" "Tu" "We" "Th" "Fr" "Sa"))))
        (month-button #t) (month-button #f)
        (at 10 (- h 41) (- w 20) 40
          (tap 'today "Jump to today" (list 'date today)
            (lambda (tree node w h n)
              (center (half w) (half h) "Jump to today" 14 bold
                      (feedback tree node (ink n) (accent n))))))
        (map day-cell (iota 42)))))

  (define (editor s w h)
    (let* ([draft (plan-draft s)] [edit? (editing? s)]
           [gap (if (> h 240) 9 3)] [row (max 4 (min 55 (/ (- h (* 4 gap) 20) 4)))]
           [step (+ row gap)] [cw (/ (- w 40) 4)]
           [date (date-label (due draft))] [err (plan-error s)])
      (define (category i)
        (let ([active (= i (tag draft))] [str (vector-ref labels i)])
          (at (+ 20 (* i cw)) (* 2 step) cw row
            (ui:animate 'active (if active 1 0) flow
              (ui:selected active
                (tap i str (list 'tag i)
                  (lambda (tree node w h n)
                    (let* ([p (unit (ui:animated node 'active))]
                           [bg (feedback tree node (mix (line n) (tag-bg i n) p) (tag-ink i n))]
                           [fg (mix (muted n) (tag-ink i n) p)])
                      (tile 2 (- (half h) 16) (- w 4) 32 16 (mix bg fg p))
                      (tile 3.5 (- (half h) 14.5) (- w 7) 29 15 bg)
                      (center (half w) (half h) str 12 bold fg)))))))))
      (apply ui:stack 'editor 'start 'start
        (at 17 0 (- w 76) row
          (ui:autofocus (ui:on-submit '(save)
            (ui:field 'title "Task name" (title draft) (lambda (v) (list 'title v))))))
        (at (- w 60) 0 44 row
          (ui:animate 'star (if (starred? draft) 1 0) pop
            (ui:selected (starred? draft)
              (tap 'priority "Star task" '(priority)
                (lambda (tree node w h n)
                  (dot (half w) (half h) 17 (feedback tree node (paper n) (sun n)))
                  (star (half w) (half h) 11 (ui:animated node 'star) n))))))
        (at 19 step (- w 170) row
          (tap 'date "Change date" '(calendar)
            (lambda (tree node w h n)
              (let ([bg (feedback tree node (line n) (ink n))] [y (half h)])
                (tile 0 2 w (- h 4) 13 bg)
                (calendar 19 y (ink n) bg)
                (text 33 y (fit-text date 13 medium (- w 57)) 13 medium (ink n))
                (chevron (- w 16) y 0 3.4 (ink n))))))
        (at (- w 145) step 128 row
          (ui:on-submit '(save)
            (ui:field 'time "Time (HH:MM)" (plan-clock s) (lambda (v) (list 'clock v)))))
        (at 18 (+ (* step 3) 18) (if edit? 51 0) row
          (if edit?
              (tap 'remove "Delete task" '(delete)
                (lambda (tree node w h n)
                  (let ([bg (feedback tree node (tag-bg 0 n) (tag-ink 0 n))])
                    (dot (half w) (half h) (min 22 (half h)) bg)
                    (trash (half w) (half h) (tag-ink 0 n) bg))))
              (ui:spacer 'remove)))
        (at (if edit? 80 20) (+ (* step 3) 18) (- w (if edit? 100 40)) row
          (let ([str (if edit? "Save changes" "Create task")])
            (tap 'save str '(save)
              (lambda (tree node w h n)
                (tile 0 1 w (- h 2) (half h) (feedback tree node (action n) (inverse n)))
                (center (half w) (half h) str 16 bold (inverse n))))))
        (at 20 (- (* step 3) 3) (- w 40) 20
          (layer 'message (lambda (tree node w h n)
            (when err (center (half w) 9 err 13 medium (tag-ink 0 n))))))
        (map category (iota 4)))))

  (define (organize s w h)
    (let* ([sort (plan-sort s)] [star? (plan-stars s)]
           [examples? (exists example? (plan-tasks s))]
           [rh (min 51 (/ h (if examples? 6 5)))])
      (define (choice i str event checked? danger?)
        (at 14 (* i rh) (- w 28) rh
          (ui:selected checked?
            (tap i str event
              (lambda (tree node w h n)
                (let* ([y (half h)] [fg (if danger? (tag-ink 0 n) (ink n))]
                       [bg (feedback tree node (if checked? (line n) (paper n)) fg)])
                  (tile 0 1 w (- h 2) 12 bg)
                  (text 10 y str 15 (if checked? bold medium) fg)
                  (cond [checked? (tick (- w 22) y 10 fg)]
                        [danger? (trash (- w 22) y fg bg)])
                  (when (= i 3) (star (- w 55) y 8 (if star? 1 0) n))))))))
      (ui:stack 'manage 'start 'start
        (choice 0 "My order" '(sort plan) (eq? sort 'plan) #f)
        (choice 1 "By time" '(sort time) (eq? sort 'time) #f)
        (choice 2 "Starred first" '(sort star) (eq? sort 'star) #f)
        (choice 3 "Only show starred" '(stars) star? #f)
        (ui:disabled (not (exists done? (all-tasks s)))
          (choice 4 "Clear completed for this day" '(clear) #f #t))
        (if examples? (choice 5 "Remove examples" '(clean) #f #t) (ui:spacer 'none)))))

  (define (sheets s open? aw ah safe-top safe-bottom w)
    (let* ([kind (plan-sheet s)] [shown? (plan-shown s)]
           [h (max 1 (- ah safe-top safe-bottom))]
           [top (if (< h 390) 48 73)]
           [bottom (if (< h 390) 4 18)]
           [body (max 1 (min (- h top bottom)
                      (case kind [(editor) 276] [(calendar) 374]
                        [else (if (exists example? (plan-tasks s)) 306 255)])))]
           [height (+ top body bottom (min 56 safe-bottom))]
           [y (- (+ safe-top h) top body bottom)]
           [width (min aw (+ w 40))]
           [name (case kind [(editor) (if (editing? s) "Edit task" "New task")]
                   [(calendar) "Choose a date"] [else "Organize"])])
      (ui:stack 'modal 'center 'start
        (ui:size #f #f
          (ui:animate 'veil (if shown? 1 0) (m:tween .21)
            (tap 'dismiss "Cancel" '(back)
              (lambda (tree node w h n)
                (c:opacity (* .40 (ui:animated node 'veil))
                  (lambda () (tile 0 0 w h 0 #x1c1227)))))))
        ;; Mount the editor active so autofocus works on the first frame.
        ;; Only the scrim needs a second render to animate its opacity.
        (ui:slide open?
          [0 y (m:spring 3.5 .89)]
          [0 (+ safe-top h (min safe-bottom 56)) (m:tween .19 'ease-in)]
          (ui:size width height
            (ui:stack 'panel 'center 'start
              (ui:gestures
                (lambda (event)
                  (event-case event
                    [(drag-end x y dx dy) (and (> dy 48) '(back))]
                    [else #f]))
                (layer 'paper (lambda (tree node w h n)
                  (tile 0 0 w (+ h 22) 25 (paper n)))))
              (panel-header name w top)
              (at 0 top w body
                ((case kind [(editor) editor] [(calendar) day-picker] [else organize])
                 s w body)))))))))
