(library (day agenda)
  (export agenda)
  (import (chezscheme) (day model) (day art) (day sky) (prefix (moi canvas) c:)
          (prefix (moi layout) l:) (prefix (moi ui) ui:) (prefix (moi motion) m:))

  (define (tabs s w h total done)
    (define step (min 87 (/ (- w 68) 3)))
    (define (tab i key str count)
      (let ([active (eq? (plan-filter s) key)] [number (if (> count 99) "99+" (number->string count))])
        (at (+ 12 (* i step)) 0 step h
          (ui:selected active
            (tap key (format "~a, ~a" str count) (list 'filter key)
              (lambda (tree node w h n)
                (let* ([a (- 1 (unit (abs (- i (track tree 'tab)))))]
                       [mid (+ 1 (half h))] [x (+ 23 (measure str 14 bold))])
                  (text 10 mid str 14 bold (feedback tree node (mix (muted n) (ink n) a) (accent n)))
                  (tile (- x 9) (- mid 9) 20 18 8
                        (feedback tree node (mix (line n) (action n) a) (if active (inverse n) (ink n))))
                  (center (+ x 1) mid number (if (> count 99) 9 11) bold (mix (muted n) (inverse n) a)))))))))
    (at 0 0 w h
      (ui:stack 'tabs 'start 'start
        (layer 'rail (lambda (tree node w h n)
          (tile 20 (- h 1) (- w 40) 1 0 (line n))
          (let* ([v (track tree 'tab)] [end (unit v)] [p (unit (- v 1))])
            (tile (+ 22 (* v step)) (- h 3) (+ 48 (* 18 end) (* -2 p)) 3 1.5 (action n)))))
        (tab 0 'all "All" total)
        (tab 1 'open "Open" (- total done))
        (tab 2 'done "Done" done)
        (at (- w 54) 2 44 (- h 4)
          (tap 'organize "Sort and filter" '(organize)
            (lambda (tree node w h n)
              (let ([bg (feedback tree node (paper n) (ink n))])
                (dot 22 (half h) 17 bg)
                (sliders 22 (half h) (ink n) bg))
              (when (plan-stars s) (dot 36 11 3.5 (accent n)))))))))

  (define (burst x y v n)
    (when (< .01 v .99)
      (do ([i 0 (+ i 1)]) ((= i 9))
        (let* ([a (+ (* 2 pi (/ i 9)) .18)] [r (+ 12 (* 12 v))]
               [x1 (+ x (* (cos a) r))] [y1 (+ y (* (sin a) r))])
          (stroke x1 y1 (+ x1 (* 3 (cos a))) (+ y1 (* 3 (sin a)))
                  (* 2.2 (- 1 v)) (if (odd? i) (accent n) (sun n)))))))
  (define (check-control t s)
    (ui:animate 'check (if (done? t) 1 0) (m:tween .4 'ease-out)
      (widget
        (lambda (tree node w h n)
          (let* ([v (ui:animated node 'check)] [q (unit (* v 1.6))]
                 [r (+ 10.1 (* 1.8 (sin (* v pi))))] [x 32] [y (half h)]
                 [green (mix #x4a9982 #x79d8be n)])
            (ring x y r 1.6 (mix (mix #xb4a9b5 #x9589a4 n) green q)
                  (feedback tree node (mix (paper n) green q) (ink n)))
            (when (> q .01) (tick x y (* 9.7 q) (mix green (paper n) q)))
            (when (eqv? (plan-burst s) (id t)) (burst x y v n))))
        (ui:checkbox 'check (title t) (done? t) (list 'toggle (id t))))))

  (define (details t w)
    (let* ([tag-name (vector-ref labels (tag t))] [time (clock-label (minutes t))]
           [name (fit-text (title t) 16 bold (- w 8))]
           [len (measure name 16 bold)] [chip (+ 26 (measure tag-name 11 medium))])
      (ui:animate 'strike (if (done? t) 1 0) (m:tween .35)
        (tap 'edit (format "Edit ~a, ~a, ~a" (title t) tag-name time) (list 'edit (id t))
          (lambda (tree node w h n)
            (let* ([v (ui:animated node 'strike)] [y (- (half h) 11)] [meta (+ y 24)]
                   [color (mix (ink n) (mix #x938a95 #xa698b2 n) v)]
                   [fg (mix (tag-ink (tag t) n) (muted n) v)]
                   [bg (mix (tag-bg (tag t) n) (line n) v)])
              (text 2 y name 16 bold (feedback tree node color (accent n)))
              (tile 1 y (* (+ 2 len) v) 1.45 .72 color)
              (tile 2 (- meta 9.3) chip 18.6 8 bg)
              (dot 12 meta 2.5 fg)
              (text 19 meta tag-name 11 medium fg)
              (clock (+ chip 20) meta (muted n) (paper n))
              (text (+ chip 31) meta time 11.5 medium (muted n))))))))

  (define (favorite t)
    (ui:animate 'star (if (starred? t) 1 0) pop
      (ui:selected (starred? t)
        (tap 'star (string-append (if (starred? t) "Unstar " "Star ") (title t))
          (list 'star (id t))
          (lambda (tree node w h n)
            (dot (- w 32) (half h) 16 (feedback tree node (paper n) (sun n)))
            (star (- w 32) (half h) 9.65 (ui:animated node 'star) n))))))
  (define (row t s i y w h last? scroll)
    (define (swipe e)
      (case (car e)
        [(long-press) (list 'edit (id t))]
        [(drag-end)
         (let ([dy (list-ref e 4)])
           (and (> (abs dy) 18)
                (scroll (* (if (> dy 0) -1 1) (max 1 (exact (round (/ (abs dy) h))))))))]
        [else #f]))
    (define (place x width el) (at x 0 width h (ui:gestures swipe el)))
    (ui:transition flow
      (at 0 (+ y (if (plan-loaded s) 0 (- 12 (* 2 i)))) w h
        (ui:stack (id t) 'start 'start
          ;; Each moving row carries its paper so titles stay legible in a reorder.
          (ui:animate 'lift (if (eqv? (plan-burst s) (id t)) 1 0) (m:tween .4 'ease-out)
            (layer 'base (lambda (tree node w h n)
              (let* ([v (ui:animated node 'lift)]
                     [flash (cond [(eqv? (plan-highlight s) (id t)) .5]
                                  [(eqv? (plan-burst s) (id t)) (sin (* pi v))]
                                  [else 0])])
                (tile 0 0 w h 0 (paper n))
                (tile 9 2 (- w 18) (- h 4) 15
                      (mix (paper n) (tag-bg (if (done? t) 2 (tag t)) n) flash)))
              (unless last? (tile 55 (- h 1) (- w 76) 1 0 (line n))))))
          (place 0 54 (check-control t s))
          (place 54 (- w 108) (details t (- w 108)))
          (place (- w 54) 54 (favorite t))))))

  (define (empty-state s)
    (let ([str (cond [(and (plan-stars s) (null? (listed-tasks s))) "No starred tasks"]
                     [(eq? 'done (plan-filter s)) "Nothing completed yet"]
                     [(eq? 'open (plan-filter s)) "All caught up"]
                     [else "A fresh start"])])
      (widget
        (lambda (tree node w h n)
          (let* ([x (half w)] [y (half h)] [drift (* 4 (sin (track tree 'time)))])
            (when (> h 123)
              (c:image "balloon.png" (l:bounds (- x 17) (+ y -62 drift) 34 46)))
            (center x (+ y 11) str 24 serif (ink n))
            (when (> h 142)
              (center x (+ y 40)
                (cond [(plan-stars s) "Use the sliders to show all tasks."]
                      [(eq? 'done (plan-filter s)) "Check off a task to see it here."]
                      [else "Enjoy the quiet or plan something new."]) 13 medium (muted n)))))
        (ui:size #f #f (ui:label 'empty str)))))

  (define (footer s w h more? pos max-pos scroll)
    (define (arrow up?)
      (let ([name (if up? 'earlier 'later)])
        (if (and more? (not (plan-notice s)))
            (at (if up? 12 (- w 56)) 6 44 48
              (ui:disabled (if up? (= pos 0) (= pos max-pos))
                (tap name (if up? "Scroll up" "Scroll down") (scroll (if up? -1 1))
                  (lambda (tree node w h n)
                    (dot 22 24 18 (feedback tree node (line n) (ink n)))
                    (chevron 22 24 (if up? pi 0) 5 (ink n))))))
            (ui:spacer name))))
    (let* ([undo (plan-undo s)] [notice (plan-notice s)] [x (if (and more? (not notice)) 62 20)])
      (ui:stack 'foot 'start 'start
        (arrow #t) (arrow #f)
        (ui:transition flow
          (at x 0 (- w (* 2 x)) h
            (tap 'add (cond [undo "Undo"] [notice "Dismiss warning"] [else "Add task"])
              (cond [undo '(undo)] [notice '(timeout)] [else '(add)])
              (lambda (tree node w h n)
                (let* ([mid (half w)] [y 30] [fg (inverse n)]
                       [scale (if (eq? node (ui:pressed tree)) .975 1)])
                  (c:translate (* mid (- 1 scale)) 0 (lambda ()
                    (c:scale scale 1 (lambda ()
                      (do ([j 1 (+ j 1)]) ((> j 5))
                        (c:opacity .035 (lambda ()
                          (tile (- 7 j) (+ 10 j) (+ (- w 14) (* j 2)) 48 24 #x3a1c42))))
                      (tile 2 5 (- w 4) 50 25 (feedback tree node (action n) fg))
                      (cond [undo
                             (text 20 y (plan-notice s) 13 medium fg)
                             (text (- w 58) y "Undo" 14 bold fg)]
                            [notice (center mid y notice 12 bold fg)]
                            [else (plus (- mid 37) y fg)
                                  (center (+ mid 12) y "Add task" 16 bold fg)])))))))))))))

  (define (agenda s w h hero total done)
    (let* ([tasks (visible-tasks s)] [count (length tasks)]
           [bar (if (< h 570) 48 55)] [foot (if (< h 570) 64 76)]
           [space (max 1 (- h hero bar foot))] [capacity (page-size space)]
           [height (min 76 (/ space capacity))] [pos (page-offset s capacity count)]
           [last (max 0 (- count capacity))] [size (min count capacity)]
           [items (list-head (list-tail tasks pos) size)]
           [scroll (lambda (step) (list 'scroll (min last (max 0 (+ step pos)))))]
           [rows (map (lambda (t i) (row t s i (* height i) w height (= i (- size 1)) scroll))
                      items (iota size))])
      (values
        (ui:stack 'agenda 'start 'start
          (heading s hero total done)
          (theme-switch s w)
          (at 0 hero w bar
            (if (plan-stars s)
                (let ([listed (listed-tasks s)])
                  (tabs s w bar (length listed) (length (filter done? listed))))
                (tabs s w bar total done)))
          (at 0 (+ hero bar) w space
            (if (null? items) (empty-state s) (apply ui:stack 'tasks 'start 'start rows)))
          (at 0 (- h foot) w foot (footer s w foot (positive? last) pos last scroll)))
        (lambda (dy) (and (not (zero? dy)) (scroll (if (> dy 0) -1 1))))))))
