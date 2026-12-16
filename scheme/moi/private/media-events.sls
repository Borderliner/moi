(library (moi private media-events)
  (export listen! listening? media-event)
  (import (chezscheme))

  ;; Do not advance app timers, paint, or dispatch unrelated events during
  ;; suspension. Only an explicitly published session gets this heartbeat.
  (define receive #f)
  (define due 0)
  (define beat 0)
  (define (listen! next)
    (unless receive (set! due 0) (set! beat 0))
    (set! receive next))
  (define (listening?) (and receive #t))
  (define (media-event time background?)
    (and receive (>= time due)
      (let ([command (receive)])
        (set! due (if command time (+ time .08)))
        (or command
            (and background? (>= time beat)
                 (begin (set! beat (+ time .25)) '(media tick #f))))))))
