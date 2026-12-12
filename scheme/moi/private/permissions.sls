(library (moi private permissions)
  (export request-permission deliver-permission)
  (import (chezscheme) (moi private native))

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
          (callback (if (positive? result) 'granted 'denied)))))))
