(library (moi private loop)
  (export run-app)
  (import (chezscheme) (moi private native) (moi private permissions))

  (define (run-app draw tap)
    (scheme-start
      (lambda args
        (guard (condition
                [else (log-line (format "Unhandled Scheme error: ~a"
                                       (with-output-to-string
                                         (lambda () (display-condition condition)))))
                      1])
          (when (member "--smoke" args)
            (let ([probe (map (lambda (x) (* x 7)) '(4 5 6))])
              (log-line (format "before GC: ~a" (car (reverse probe))))
              (collect)
              (log-line (format "after GC: ~a" (car (reverse probe))))))
          (let loop ([deadline 0.0])
            (let ([event (poll)])
              (case event
                [(1) (close-sensor) (log-line "stopped") 0]
                [(3) (close-sensor) (log-line "paused") (loop 0.0)]
                [else
                 (when (= event 4) (log-line "resumed"))
                 (deliver-permission)
                 (cond [(zero? (active)) (delay-ms 50) (loop 0.0)]
                       [else
                        (when (= event 2)
                          (let ([x (pointer-x)] [y (pointer-y)])
                            (when (and (<= 0 x 359) (<= 0 y 639)) (tap x y))))
                        (let ([now (seconds)])
                          (if (or (> event 0) (>= now deadline))
                              (let ([interval (draw now)])
                                (present)
                                (loop (+ now interval)))
                              (begin (delay-ms 12) (loop deadline))))])]))))))))
