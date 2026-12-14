(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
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
            (m:with-effects d (m:after 'done .2)))]
       [(done) (finish!) d]
       [else (update d event)])]
    [else (update d event)]))
(ui:run-viewport (deck-update (demo-deck) [id "4.mp4"]) exercise observe)
