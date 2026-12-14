(library (moi private permissions)
  (export request-permission deliver-permission permission-pending?)
  (import (chezscheme) (moi private native))

  (define permission-handler #f)
  (define (permission-pending?) (and permission-handler #t))
  (define (request-permission name callback)
    (cond [permission-handler (callback 'busy)]
          [(zero? (start-permission name)) (callback 'unavailable)]
          [else (set! permission-handler callback)]))

  (define (deliver-permission)
    (and permission-handler
         (let ([result (permission-result)] [callback permission-handler])
           (and (not (zero? result))
                (begin
                  (set! permission-handler #f)
                  (callback (if (positive? result) 'granted 'denied))
                  #t))))))
