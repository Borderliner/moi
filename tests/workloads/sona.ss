(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
        (prefix (moi layout) l:) (sona sheet) (sona collection) (sona transport)
        (moi private trace) (sona model) (sona view) (sona app) (tests fixtures catalog))

;; Start with the same local video on every run. Do not time a placeholder.
(define attempts 0)
(define mounted #f)
(define (observe d screen safe)
  (ui:paint (lambda (tree node) (set! mounted tree)) (view d screen safe)))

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
  (find (lambda (n) (eq? (ui:node-role n) 'lazy-column)) (ui:nodes mounted)))
;; Inspect the production shelf outside the timed phases. Change pages
;; while the panel is opening and reverse it while its rows are moving.
(define (check-shelf wide?)
  (define t (ui:make-tree))
  (define width (if wide? 420 320))
  (define playhead 0)
  (define area (l:bounds 0 0 (if wide? 1040 360) 720))
  (define (mount open? tab)
    (let* ([d (deck-update (demo-deck) [browser tab] [sheet open?] [position playhead]
                [catalog tracks] [browse tracks] [items tracks])]
           [panel (shelf d width 680)])
      (ui:reconcile! t
        (ui:stack 'root 'start 'start
          (if wide? (side-sheet open? 600 20 1040 width 680 panel)
                    (library-sheet open? 20 20 720 width 680 panel))) area)))
  (define (box key)
    (ui:node-bounds (find (lambda (n) (eq? key (ui:node-key n))) (ui:nodes t))))
  (define (check queue?)
    (let* ([surface (box 'frost)] [pad (if wide? 18 12)]
           [count (box (if queue? 'queue-count 'library-count))]
           [button (box (if queue? 'order 'queue-all))]
           [row (box 'track)])
      (define (near x y) (assert (< (abs (- x y)) 1e-5)))
      (near (l:x count) (+ (l:x surface) pad 5))
      (near (l:y count) (+ (l:y surface) (if queue? 118 164)))
      (near (l:y count) (l:y button))
      (assert (<= (+ (l:x count) (l:width count)) (l:x button)))
      (near (l:x row) (+ (l:x surface) pad))
      (near (l:y row) (+ (l:y surface) (if queue? 165 211)))))
  (mount #f 'library)
  (mount #t 'queue)
  (do ([i 0 (+ i 1)]) ((= i 18))
    (when (= i 4) (mount #t 'library))
    (when (= i 6) (mount #f 'library))
    (when (= i 9) (mount #t 'queue))
    (ui:advance! t (/ 1.0 60))
    (check (or (< i 4) (>= i 9))))
  (ui:advance! t 1)
  (mount #t 'library)
  (check #f)
  ;; Jump to the far end, then advance playback without rebuilding the
  ;; window. A newly created row painter would discard its fitted labels.
  (let ([lane (find (lambda (n) (eq? (ui:node-role n) 'lazy-column)) (ui:nodes t))])
    (ui:scroll-to! t lane (ui:scroll-limit lane)))
  (let* ([last-key (Track-source (car (last-pair tracks)))]
         [row (lambda () (find (lambda (n) (eq? (ui:node-key n) 'track)) (ui:nodes t)))]
         [painter (ui:node-painter (row))])
    (set! playhead .5)
    (mount #t 'library)
    (assert (find (lambda (n) (equal? (ui:node-key n) last-key)) (ui:nodes t)))
    (assert (eq? painter (ui:node-painter (row))))))
;; A drag through the actual music, windowed film and fullscreen controls
;; must never issue an intermediate decoder command.
(define (check-scrub panel w h)
  (define t (ui:make-tree))
  (define d (deck-update (demo-deck) [duration 100] [position 10] [status 'playing]))
  (define (mount)
    (ui:reconcile! t (panel d w) (l:bounds 0 0 w h)))
  (mount)
  (let* ([node (find (lambda (n) (eq? (ui:node-key n) 'seek)) (ui:nodes t))]
         [b (ui:node-bounds node)] [y (+ (l:y b) (/ (l:height b) 2))]
         [x (l:x b)] [end (+ x (l:width b))])
    (ui:input! t (list 'down (+ x 16) y 0))
    (do ([i 1 (+ i 1)]) ((> i 40))
      (let ([reply (ui:input! t (list 'move (if (odd? i) (+ x 36) end) y (/ i 120)))])
        (assert (eq? (car reply) 'preview-seek))
        (set! d (deck-update d [scrub (cadr reply)]))
        (mount)))
    (let ([reply (ui:input! t (list 'up end y .4))])
      (assert (and (eq? (car reply) 'seek) (= 100 (cadr reply)))))))
(define (list-step d)
  (let* ([nodes (ui:nodes mounted)]
         [lane (find (lambda (n) (eq? (ui:node-role n) 'lazy-column)) nodes)]
         [count (length (filter (lambda (n) (eq? (ui:node-key n) 'track)) nodes))])
    (assert (and lane (< 0 count 40) (> (ui:scroll-limit lane) 20000)))
    (when (zero? scrolls)
      (stage! (if (eq? (deck-browser d) 'library) 'titles-scroll 'queue-scroll)))
    (ui:scroll-by! mounted lane 38)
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
        (let* ([lane (list-lane)] [box (ui:node-bounds lane)])
          (assert (= 0 (ui:scroll-position lane)))
          (assert (= 1 (swipe! (inexact (+ (l:x box) (* .5 (l:width box))))
                               (inexact (+ (l:y box) (* .85 (l:height box)))))))
          (stage! 'swipe)
          (m:with-effects d (m:after 'done .9)))]
       [(done)
        (stop!)
        (let ([travel (ui:scroll-position (list-lane))])
          (note! (format "SWIPE ~a" (exact (round travel))))
          (assert (if (ui:reduced-motion? mounted) (< (abs (- travel 120)) 1) (> travel 400))))
        (check-shelf #f) (check-shelf #t)
        (check-scrub (lambda (d w) (transport d w 280)) 370 280)
        (check-scrub film-controls 920 112)
        (check-scrub cinema-controls 370 54)
        (finish!) d]
       [else (update d event)])]
    [else (update d event)]))
(ui:run-viewport (deck-update (demo-deck) [id "4.mp4"]) exercise observe)
