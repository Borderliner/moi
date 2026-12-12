;; Run from the project root. Supply deterministic native responses to the
;; production Scheme event loop without prompting for Android permissions.
(import (chezscheme))

(let ()
  (define pending 0)
  (define submitted? #t)
  (define sensor? #f)
  (define closed? #f)
  (define startup #f)
  (define result #f)
  (define (mock name)
    (cond
      [(equal? name "moi_request_permission") (lambda (_) (if submitted? 1 0))]
      [(equal? name "moi_permission_result")
       (lambda () (let ([r pending]) (set! pending 0) r))]
      [(equal? name "moi_next") (lambda () 1)]
      [(equal? name "moi_power") (lambda () -1)]
      [(equal? name "moi_sensor_open") (lambda () (if sensor? 1 0))]
      [(equal? name "moi_sensor_axis") (lambda (n) (+ 0.5 n))]
      [(equal? name "moi_sensor_close") (lambda () (set! closed? #t))]
      [(equal? name "moi_log") (lambda (_) (void))]
      [else (lambda args (error 'mock "unexpected call" name))]))
  (define-syntax foreign-procedure
    (syntax-rules () [(_ name args ret) (mock name)]))
  (define (scheme-start p) (set! startup p))
  (include "scheme/moi.ss")
  (define (record r) (set! result r))

  (assert (not (battery)))
  (assert (not (accelerometer)))
  (set! sensor? #t)
  (assert (equal? (accelerometer) '#(0.5 1.5 2.5)))
  (request-permission "test" record)
  (deliver-permission)
  (assert (not result))
  (request-permission "test" record)
  (assert (eq? result 'busy))
  (set! pending 1)
  (deliver-permission)
  (assert (eq? result 'granted))
  (request-permission "test" record)
  (set! pending -1)
  (deliver-permission)
  (assert (eq? result 'denied))
  (set! submitted? #f)
  (request-permission "test" record)
  (assert (eq? result 'unavailable))
  (set! submitted? #t)
  (set! result #f)
  (request-permission "test" record)
  (set! pending 1)
  (run-app #f #f)
  (assert (zero? (startup)))
  (assert closed?)
  (assert (not result))
  (display "PASS permission, shutdown and sensor checks\n"))
