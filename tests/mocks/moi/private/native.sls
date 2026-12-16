(library (moi private native)
  (export log-line clear rect text present poll link-url pointer-x pointer-y active seconds delay-ms wait-event wake-event
          haptic power open-sensor axis open-gyro gyro-axis close-sensor start-permission permission-result mock!)
  (import (chezscheme))

  ;; Resolve at call time so tests can substitute the clock and SDL event stream.
  (define handlers (make-eq-hashtable))
  (define (mock! name proc) (hashtable-set! handlers name proc))
  (define-syntax mock
    (syntax-rules ()
      [(_ name ...)
       (begin
         (define (name . args)
           (let ([handler (hashtable-ref handlers 'name #f)])
             (unless handler (error 'name "unexpected native call"))
             (apply handler args))) ...)]))
  (mock log-line clear rect text present poll link-url pointer-x pointer-y active seconds delay-ms wait-event wake-event
            haptic power open-sensor axis open-gyro gyro-axis close-sensor start-permission permission-result))
