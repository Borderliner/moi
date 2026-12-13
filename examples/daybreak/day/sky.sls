(library (day sky)
  (export landscape heading theme-switch)
  (import (chezscheme) (day model) (day art) (prefix (moi canvas) c:)
          (prefix (moi layout) l:) (prefix (moi ui) ui:))

  (define (bird x y r t n)
    (let ([dy (* r (+ .35 (* .22 (sin (* t 3)))))] [col (mix #x734050 #xffe6cd n)])
      (for-each (lambda (k)
                  (let ([d (* k r)])
                    (stroke x y (+ x (* d .46)) (- y dy) 1.15 col)
                    (stroke (+ x (* d .46)) (- y dy) (+ x d) (- y dy .35) 1 col)))
                '(-1 1))))
  (define (sky tree n sx sy top)
    (let* ([time (if (ui:reduced-motion? tree) 0 (track tree 'time))]
           [sway (sin (* .63 time))] [lift (cos (* 1.16 time))]
           [intro (track tree 'intro)] [scene (l:bounds 0 0 360 204)])
      (when (< n 1) (c:image "dawn.png" scene))
      (when (> n 0) (c:opacity n (lambda () (c:image "night.png" scene))))
      (when (> n .02)
        (do ([i 0 (+ i 1)]) ((= i 12))
          (let* ([x (+ 147 (mod (* 37 i) 164))] [y (+ 12 (mod (* 47 i) 70))]
                 [r (+ 1.2 (* .97 (sin (+ i (* 2 time)))))])
            (c:opacity (* n .84)
              (lambda ()
                (tile (- x r) y (* 2 r) .8 .4 #xfff8cc)
                (tile x (- y r) .8 (* 2 r) .4 #xfff8cc))))))
      (c:opacity (- 1 (* .85 n))
        (lambda ()
          (bird (+ 191 (* 5 sway)) (+ 61 (* lift 2)) 4.2 time n)
          (bird (+ 206 (* 5 sway)) (+ 55 lift) 3.2 (+ time .4) n)
          (bird (+ 202 (* 5 sway)) (+ 70 lift) 2.4 (- time .8) n)))
      (do ([i 0 (+ i 1)]) ((= i 6))
        (let ([phase (+ (* 1.6 time) (* i 4.6))])
          (c:opacity (+ .35 (* .3 (cos phase)))
            (lambda ()
              (tile (+ 216 (* 8 (sin phase))) (+ 146 (* i 3)) (+ 9 (* 6 (cos phase)))
                    .85 .4 #xfff7ce)))))
      (c:with ([translate (+ 271 (* 4.5 sway))
                          (+ (max 58 (+ 33 (/ top sy))) (* lift 4) (* 18 (- 1 intro)))]
               [scale (min 1 (/ sy sx)) (min 1 (/ sx sy))]
               [rotate (* .044 sway)])
        (c:image "balloon.png" (l:bounds -24 -32.64 48 65.28)))))
  (define (landscape hero top)
    (layer 'sky
      (lambda (tree node w h n)
        (let ([sx (/ w 360)] [sy (/ (+ hero 27) 204)])
          (c:scale sx sy (lambda () (sky tree n sx sy top))))
        (tile 0 hero w (+ 26 (- h hero)) 26 (paper n)))))
  (define (progress x y fraction col bg)
    (ring x y 9.5 2.2 (mix bg col .16) bg)
    (when (> fraction .008)
      (let ([count (max 1 (exact (ceiling (* 30 fraction))))])
        (let loop ([i 1] [a x] [b (- y 8.4)])
          (when (<= i count)
            (let* ([theta (/ (* 2 pi fraction i) count)]
                   [u (+ x (* 8.4 (sin theta)))] [v (- y (* 8.4 (cos theta)))])
              (stroke a b u v 2.3 col)
              (loop (+ 1 i) u v))))))
    (tick x y 7 col))
  (define (heading s hero total done)
    (let* ([day (plan-day s)] [date (date-label day)] [label (day-label day (plan-today s))]
           [copy (format "~a of ~a complete" done total)])
      (at 9 2 207 (- hero 20)
        (tap 'date (string-append date ", " copy ". Choose date") '(calendar)
          (lambda (tree node w h n)
            (let* ([scale (min 1 (/ hero 164))] [base (* 28 scale)]
                   [compact? (< hero 180)] [summary (+ (* 108 scale) (if compact? 5 0))]
                   [backing (mix #xffebc3 #x483569 n)]
                   [top (mix #xffe1c4 #x29204e n)] [col (feedback tree node (ink n) top)]
                   [a (track tree 'intro)]
                   [size (cond [(> (string-length label) 8) 35] [(> (string-length label) 6) 40] [else 52])])
              (c:translate 0 (* 7 (- 1 a)) (lambda ()
                (calendar 21 base col top)
                (text 36 base date 13 medium col)
                (chevron (+ 46 (measure date 13 medium)) base 0 3.4 col)
                (text 12 (* 67 scale) label (* size scale) serif col)
                ;; On shorter displays the ridge sits behind the count.
                (when compact?
                  (tile 9 (- summary 13) (+ 42 (measure copy 13 medium)) 26 13 backing))
                (progress 23 summary (unit (track tree 'progress)) col backing)
                (text 40 summary copy 13 medium col)))))))))
  (define (theme-switch s w)
    (at (- w 56) 8 44 44
      (tap 'theme (if (plan-night s) "Switch to daylight" "Switch to night") '(night)
        (lambda (tree node w h n)
          (let ([bg (feedback tree node (mix #xffeddb #x42385f n) (ink n))])
            (dot 22 22 17.5 bg)
            (sun-moon 22 22 n bg)))))))
