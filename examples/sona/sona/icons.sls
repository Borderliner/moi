(library (sona icons)
  (export glyph icon-button playing-bars)
  (import (chezscheme) (prefix (moi canvas) c:) (prefix (moi ui) ui:) (sona art))

  (define heart
    '((0 8.8) (-3.8 5.7) (-7 2.8) (-9 -.2) (-9.8 -3) (-9.4 -5) (-8.4 -6.8)
      (-6.6 -8) (-4.2 -8.35) (-2 -7.9) (0 -6.1) (2 -7.9) (4.2 -8.35)
      (6.6 -8) (8.4 -6.8) (9.4 -5) (9.8 -3) (9 -.2) (7 2.8) (3.8 5.7)))
  (define (glyph kind x y scale col)
    (define (s points) (stroke points 1.8 col))
    (define (tip x y) (s (list (list (- x 3) (- y 3)) (list x y) (list (- x 3) (+ y 3)))))
    (define (next)
      (c:fill-path '((-8 -8) (4.5 -.6) (4.5 .6) (-8 8) (-9 7) (-9 -7)) col)
      (tile 5 -8 3.4 16 1.7 col))
    (c:with ([translate x y] [scale scale scale])
      (case kind
        [(logo)
         (c:with ([rotate .32])
           (for-each (lambda (k h) (tile (- (* k 5.4) 1.8) (- h) 3.6 (* h 2) 1.8 col))
             '(-2 -1 0 1 2) '(4 9.5 13.5 9.5 4)))]
        [(play) (c:fill-path '((-5 -10) (10 -1.5) (11 0) (10 1.5) (-5 10) (-7 9.8) (-7.8 8.5) (-7.8 -8.5) (-7 -9.8)) col)]
        [(pause) (tile -8 -10 5.6 20 1.8 col) (tile 2.4 -10 5.6 20 1.8 col)]
        [(next) (next)]
        [(previous) (c:with ([rotate (acos -1)]) (next))]
        [(heart) (stroke (append heart (list (car heart))) 1.9 col)]
        [(filled) (c:fill-path heart col)]
        [(add) (s '((-8 0) (8 0))) (s '((0 -8) (0 8)))]
        [(close) (s '((-6 -6) (6 6))) (s '((6 -6) (-6 6)))]
        [(queue)
         (s '((-10 -7) (9 -7))) (s '((-10 0) (2 0))) (s '((-10 7) (-1 7)))
         (c:fill-path '((4 1) (11 5.5) (4 10)) col)]
        [(sound silent)
         (c:fill-path '((-10 -3.4) (-6 -3.4) (-.5 -8.4) (.4 -8.2) (.4 8.2) (-.5 8.4) (-6 3.4) (-10 3.4)) col)
         (if (eq? kind 'silent)
             (begin (s '((4 -3) (10 3))) (s '((4 3) (10 -3))))
             (begin (s '((4 -3.5) (5.4 -1.6) (5.7 0) (5.4 1.6) (4 3.5)))
                    (s '((7.2 -6.7) (9.3 -3.7) (10 0) (9.3 3.7) (7.2 6.7)))))]
        [(shuffle)
         (s '((-10 -6) (-7 -6) (-4.6 -5.3) (-2.8 -3.4)))
         (s '((2.8 3.6) (4.6 5.4) (7 6) (10 6))) (tip 10 6)
         (s '((-10 6) (-7 6) (-5 5.5) (-3.4 4.3) (3.4 -4.3) (5 -5.5) (7 -6) (10 -6))) (tip 10 -6)]
        [(repeat one)
         (s '((-9 1) (-9 -3) (-8 -5.4) (-5.8 -6.5) (7 -6.5))) (tip 7 -6.5)
         (c:with ([rotate (acos -1)])
           (s '((-9 1) (-9 -3) (-8 -5.4) (-5.8 -6.5) (7 -6.5))) (tip 7 -6.5))
         (when (eq? kind 'one) (center 0 0 "1" 10 strong col))]
        [(expand shrink)
         (for-each (lambda (a)
                     (c:with ([rotate (* a (acos 0))])
                       (s (if (eq? kind 'expand) '((3 -9) (9 -9) (9 -3))
                              '((3 -9) (3 -3) (9 -3))))))
                   '(0 1 2 3))]
        [(film)
         (s '((-9 -7) (9 -7) (9 7) (-9 7) (-9 -7)))
         (c:fill-path '((-2.5 -4) (4 0) (-2.5 4)) col)])))
  (define (icon-button key name event kind scale col selected)
    (ui:selected selected
      (button key name event
        (lambda (tree node w h)
          (let* ([x (* w .5)] [y (* h .5)] [r (min x y 23)]
                 [pressed (eq? node (ui:pressed tree))])
            (veil (active? tree node) (- x r) (- y r) (* 2 r) (* 2 r) r white)
            (let* ([love? (memq kind '(heart filled))]
                   [v (if love? (track tree 'favorite) 0)]
                   [pulse (if love? (* .23 (sin (* 3.14159 v))) 0)])
              (glyph kind x y (* scale (if pressed .86 (+ 1 pulse))) col))
            (when (and selected (memq kind '(repeat one shuffle))) (disk x (+ y 16) 1.75 col)))))))
  (define (playing-bars x y time col)
    (for-each
      (lambda (i)
        (let ([h (+ 10 (* 6 (sin (+ (* time 7) (* i 1.8)))))])
          (tile (+ x -9 (* i 5)) (- y (* h .5)) 3.2 h 1.6 col)))
      '(0 1 2 3))))
