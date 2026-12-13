(library (mona icons)
  (export glyph icon-button playing-bars)
  (import (chezscheme) (moi syntax) (prefix (moi canvas) c:) (prefix (moi ui) ui:) (mona art))

  (defn glyph [kind x y scale col]
    ;; Size the vector mask on the physical pixel grid at fractional DPI.
    (let* ([dpi (c:display-scale)] [size (/ (round (* 28 scale dpi)) dpi)]
           [left (- x (* size .5))] [top (- y (* size .5))])
      (c:svg (format "icons/~a.svg" kind) (bounds left top size size) col)))

  (defview icon-button [key name event kind scale col selected]
    (ui:selected selected
      (button key name event
        (fn [tree node w h]
          (let* ([x (* w .5)] [y (* h .5)] [r (min x y 23)]
                 [pressed (eq? node (ui:pressed tree))])
            (veil (active? tree node) (- x r) (- y r) (* 2 r) (* 2 r) r white)
            (let* ([love? (memq kind '(heart filled))]
                   [v (if love? (track tree 'favorite) 0)]
                   [pulse (if love? (* .23 (sin (* 3.14159 v))) 0)])
              (glyph kind x y (* scale (if pressed .86 (+ 1 pulse))) col))
            (when (and selected (memq kind '(repeat one shuffle))) (disk x (+ y 16) 1.75 col)))))))
  (defn playing-bars [x y time col]
    (for-each
      (fn [i]
        (let ([h (+ 10 (* 6 (sin (+ (* time 7) (* i 1.8)))))])
          (tile (+ x -9 (* i 5)) (- y (* h .5)) 3.2 h 1.6 col)))
      '(0 1 2 3))))
