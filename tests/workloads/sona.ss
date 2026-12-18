(import (chezscheme) (only (moi test) expect) (prefix (moi) m:) (prefix (moi container) container/)
        (prefix (moi canvas) canvas/)
        (prefix (moi layout) l:) (sona sheet) (sona collection) (sona transport)
        (moi private trace) (sona model) (sona view) (sona app) (tests fixtures catalog))

;; Start with the same local video on every run. Do not time a placeholder.
(define attempts 0)
(define mounted #f)
(define (observe d screen safe)
  (container/paint (lambda (tree node) (set! mounted tree)) (view d screen safe)))

;; Keep the viewport, queue and player active. Only the six original fixtures
;; need files. Generated entries exercise long titles and unique row keys.
(define tracks
  (cons (car samples)
    (map (lambda (i)
           (Track (format "Music/Recordings/Album ~a/Extended version ~a.flac" (div i 12) i)
                  (format "Track ~a – A long title for a live recording" i)
                  "An artist with a long name" #f #f 323 #f "Live"))
         (iota 431))))
(define scrolls 0)
(define swipe! (foreign-procedure "bench_swipe" (double double) int))
(define (list-lane)
  (find (lambda (n) (eq? (container/node-role n) 'lazy-column)) (container/nodes mounted)))
;; After the timed phases, compare layout against the dimensions of the
;; painted texture, including complex scripts, font changes and UTF-16 pairs.
(define (check-labels)
  (define (check text size font weight)
    (let ([before (canvas/measure-text size text font weight)])
      (canvas/opacity 0 (lambda () (canvas/label 0 0 size 0 text font weight)))
      (let ([after (canvas/measure-text size text font weight)])
        (expect (and (= (l:width before) (l:width after))
                     (= (l:height before) (l:height after)))))))
  (for-each
    (lambda (text)
      (check text 14 "fonts/Outfit_500Medium.ttf" 'normal)
      (check text 14 #f 'bold)
      (check text 17 #f 'medium))
    '("Track 10 – Live…" "café" "آهنگ ۴۲" "A 🤖 שלום" "Line 1\nLine 2")))
;; Inspect the production shelf outside the timed phases. Change pages
;; while the panel is opening and reverse it while its rows are moving.
(define (check-shelf wide?)
  (define t (container/make-tree))
  (define width (if wide? 420 320))
  (define playhead 0)
  (define area (l:bounds 0 0 (if wide? 1040 360) 720))
  (define (mount open? tab)
    (let* ([d (deck-update (demo-deck) [browser tab] [sheet open?] [position playhead]
                [catalog tracks] [browse tracks] [items tracks])]
           [panel (shelf d width 680)])
      (container/reconcile! t
        (container/stack 'root 'start 'start
          (if wide? (side-sheet open? 600 20 1040 width 680 panel)
                    (library-sheet open? 20 20 720 width 680 panel))) area)))
  (define (box key)
    (container/node-bounds (find (lambda (n) (eq? key (container/node-key n))) (container/nodes t))))
  (define (check queue?)
    (let* ([surface (box 'frost)] [pad (if wide? 18 12)]
           [count (box (if queue? 'queue-count 'library-count))]
           [button (box (if queue? 'order 'queue-all))]
           [row (box 'track)])
      (define (near x y) (expect (< (abs (- x y)) 1e-5)))
      (near (l:x count) (+ (l:x surface) pad 5))
      (near (l:y count) (+ (l:y surface) (if queue? 118 164)))
      (near (l:y count) (l:y button))
      (expect (<= (+ (l:x count) (l:width count)) (l:x button)))
      (near (l:x row) (+ (l:x surface) pad))
      (near (l:y row) (+ (l:y surface) (if queue? 165 211)))))
  (mount #f 'library)
  (mount #t 'queue)
  (do ([i 0 (+ i 1)]) ((= i 18))
    (when (= i 4) (mount #t 'library))
    (when (= i 6) (mount #f 'library))
    (when (= i 9) (mount #t 'queue))
    (container/advance! t (/ 1.0 60))
    (check (or (< i 4) (>= i 9))))
  (container/advance! t 1)
  (mount #t 'library)
  (check #f)
  ;; Jump to the far end, then advance playback without rebuilding the
  ;; window. A newly created row painter would discard its fitted labels.
  (let ([lane (find (lambda (n) (eq? (container/node-role n) 'lazy-column)) (container/nodes t))])
    (container/scroll-to! t lane (container/scroll-limit lane)))
  (let* ([last-key (Track-source (car (last-pair tracks)))]
         [row (lambda () (find (lambda (n) (eq? (container/node-key n) 'track)) (container/nodes t)))]
         [painter (container/node-painter (row))])
    (set! playhead .5)
    (mount #t 'library)
    (expect (find (lambda (n) (equal? (container/node-key n) last-key)) (container/nodes t)))
    (expect (eq? painter (container/node-painter (row))))))
;; A drag through the actual music, windowed film and fullscreen controls
;; must never issue an intermediate decoder command.
(define (check-scrub panel w h)
  (define t (container/make-tree))
  (define d (deck-update (demo-deck) [duration 100] [position 10] [status 'playing]))
  (define (mount)
    (container/reconcile! t (panel d w) (l:bounds 0 0 w h)))
  (mount)
  (let* ([node (find (lambda (n) (eq? (container/node-key n) 'seek)) (container/nodes t))]
         [b (container/node-bounds node)] [y (+ (l:y b) (/ (l:height b) 2))]
         [x (l:x b)] [end (+ x (l:width b))])
    (container/input! t (list 'down (+ x 16) y 0))
    (do ([i 1 (+ i 1)]) ((> i 40))
      (let ([reply (container/input! t (list 'move (if (odd? i) (+ x 36) end) y (/ i 120)))])
        (expect (eq? (car reply) 'preview-seek))
        (set! d (deck-update d [scrub (cadr reply)]))
        (mount)))
    (let ([reply (container/input! t (list 'up end y .4))])
      (expect (and (eq? (car reply) 'seek) (= 100 (cadr reply)))))))
(define (list-step d)
  (let* ([nodes (container/nodes mounted)]
         [lane (find (lambda (n) (eq? (container/node-role n) 'lazy-column)) nodes)]
         [count (length (filter (lambda (n) (eq? (container/node-key n) 'track)) nodes))])
    (expect (and lane (< 0 count 40) (> (container/scroll-limit lane) 20000)))
    (when (zero? scrolls)
      (stage! (if (eq? (deck-browser d) 'library) 'titles-scroll 'queue-scroll)))
    (container/scroll-by! mounted lane 38)
    (set! scrolls (+ scrolls 1))
    (m:with-effects (deck-update d [position (+ 1/30 (deck-position d))])
      (m:after (if (< scrolls 60) 'scroll 'switch) .001))))
(define (exercise d event)
  (case (car event)
    [(start) (m:extend-effects [s (update d event)]
               (m:with-effects s (m:after 'check .5)))]
    [(timer)
     (case (cadr event)
       [(check)
        (set! attempts (+ 1 attempts))
        (cond [(and (eq? (deck-status d) 'paused) (deck-playing-video d))
               (m:with-effects d (m:after 'show .35))]
              [(or (eq? (deck-status d) 'failed) (> attempts 20))
               (error 'sona "Video failed to pause")]
              [else (m:with-effects d (m:after 'check .25))])]
       [(show)
        (stage! 'library)
        (m:extend-effects [next (update d '(library))]
          (m:with-effects next (m:after 'hide-sheet .65)))]
       [(hide-sheet)
        (stage! 'dismiss)
        (m:extend-effects [next (update d '(back))]
          (m:with-effects next (m:after 'populate .65)))]
       [(populate)
        (stop!)
        (m:with-effects
          (deck-update (demo-deck) [sheet #t] [items tracks] [catalog tracks] [browse tracks]
            [status 'playing] [duration 71])
          (m:after 'scroll .6))]
       [(scroll) (list-step d)]
       [(switch)
        (stop!)
        (set! scrolls 0)
        (if (eq? (deck-browser d) 'library)
            (m:with-effects (deck-update d [browser 'queue]) (m:after 'scroll .4))
            (m:with-effects (deck-update d [browser 'library]) (m:after 'swipe .4)))]
       [(swipe)
        (let* ([lane (list-lane)] [box (container/node-bounds lane)])
          (expect (= 0 (container/scroll-position lane)))
          (expect (= 1 (swipe! (inexact (+ (l:x box) (* .5 (l:width box))))
                               (inexact (+ (l:y box) (* .85 (l:height box)))))))
          (stage! 'swipe)
          (m:with-effects d (m:after 'done .9)))]
       [(done)
        (stop!)
        (let ([travel (container/scroll-position (list-lane))])
          (note! (format "SWIPE ~a" (exact (round travel))))
          (expect (if (container/reduced-motion? mounted) (< (abs (- travel 120)) 1) (> travel 400))))
        (check-labels)
        (check-shelf #f) (check-shelf #t)
        (check-scrub (lambda (d w) (transport d w 280)) 370 280)
        (check-scrub film-controls 920 112)
        (check-scrub cinema-controls 370 54)
        (finish!) d]
       [else (update d event)])]
    [else (update d event)]))
(container/run-viewport (deck-update (demo-deck) [id "4.mp4"]) exercise observe)
