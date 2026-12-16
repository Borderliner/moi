(library (moi private permissions)
  (export submit! request-permission deliver-permission permission-pending?)
  (import (chezscheme) (moi private native))

  (define permission-handler #f)
  (define (permission-pending?) (and permission-handler #t))
  (define (request-permission name callback)
    (submit! (lambda () (start-permission name)) callback))

  (define (submit! start callback)
    (if permission-handler (callback 'busy)
        (case (start)
          [(-1) (callback 'busy)]
          [(0) (callback 'unavailable)]
          [else (set! permission-handler callback)])))

  (define (deliver-permission)
    (and permission-handler
         (let ([result (permission-result)] [callback permission-handler])
           (and (not (zero? result))
                (begin
                  (set! permission-handler #f)
                  (callback (if (positive? result) 'granted 'denied))
                  #t))))))
