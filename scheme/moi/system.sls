(library (moi system)
  (export platform capabilities capability-status linked-modules supports?)
  (import (chezscheme) (prefix (moi private capabilities) catalog:))

  ;; The host supplies only build-time identifiers. Plain Chez can still
  ;; query a named target, e.g. when running tools or tests.
  (define host
    (and (foreign-entry? "moi_system_info")
         (call-with-port (open-string-input-port ((foreign-procedure "moi_system_info" () string)))
           (lambda (port)
             (let loop ()
               (let ([value (read port)])
                 (if (eof-object? value) '() (cons value (loop)))))))))
  (define (platform) (and host (car host)))
  (define (linked-modules) (if host (list-copy (cdr host)) '()))
  (define (capabilities) (catalog:names))
  (define capability-status
    (case-lambda
      [(name) (catalog:current-status name (platform))]
      [(name target) (catalog:status name target)]))
  (define (supports? name)
    (catalog:enabled? name (platform) (if host (cdr host) '()))))
