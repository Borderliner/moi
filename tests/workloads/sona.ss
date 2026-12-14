(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
        (moi private trace) (sona model) (sona view) (sona app) (tests fixtures catalog))

;; Start with the same local video on every run. Do not time a placeholder.
(define attempts 0)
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
          (m:with-effects next (m:after 'done .65)))]
       [(done) (finish!) d]
       [else (update d event)])]
    [else (update d event)]))
(ui:run-viewport (deck-update (demo-deck) [id "4.mp4"]) exercise view)
