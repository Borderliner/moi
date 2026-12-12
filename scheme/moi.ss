;; Loaded together with one application and compiled into app.boot.
;; These functions run on the SDL main thread, including all callbacks.
(define log-line (foreign-procedure "moi_log" (string) void))
(define clear (foreign-procedure "moi_clear" (int) void))
(define rect (foreign-procedure "moi_rect" (int int int int int) void))
(define text (foreign-procedure "moi_text" (int int int int string) void))
(define present (foreign-procedure "moi_present" () void))
(define poll (foreign-procedure "moi_next" () int))
(define pointer-x (foreign-procedure "moi_x" () int))
(define pointer-y (foreign-procedure "moi_y" () int))
(define active (foreign-procedure "moi_active" () int))
(define seconds (foreign-procedure "moi_seconds" () double))
(define delay-ms (foreign-procedure "moi_delay" (int) void))
(define haptic (foreign-procedure "moi_haptic" () void))
(define power (foreign-procedure "moi_power" () int))
(define open-sensor (foreign-procedure "moi_sensor_open" () int))
(define axis (foreign-procedure "moi_sensor_axis" (int) double))
(define close-sensor (foreign-procedure "moi_sensor_close" () void))
(define start-permission (foreign-procedure "moi_request_permission" (string) int))
(define permission-result (foreign-procedure "moi_permission_result" () int))

(define (center top size color label)
  (text (- 180 (* 4 size (string-length label))) top size color label))

(define (battery)
  (let ([p (power)]) (and (<= 0 p 100) p)))

(define (accelerometer)
  (and (= 1 (open-sensor))
       (let* ([x (axis 0)] [y (axis 1)] [z (axis 2)]) (vector x y z))))

(define permission-handler #f)
(define (request-permission name callback)
  (cond [permission-handler (callback 'busy)]
        [(zero? (start-permission name)) (callback 'unavailable)]
        [else (set! permission-handler callback)]))

(define (deliver-permission)
  (when permission-handler
    (let ([result (permission-result)] [callback permission-handler])
      (unless (zero? result)
        (set! permission-handler #f)
        (callback (if (positive? result) 'granted 'denied))))))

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
                            (begin (delay-ms 12) (loop deadline))))])])))))))
