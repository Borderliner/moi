(library (moi async)
  (export perform perform-when cancel watch flush)
  (import (chezscheme) (only (moi private workers) perform cancel watch flush))

  ;; Both branches return a command for the same key. Only the worker
  ;; thread evaluates the body, and only the active branch needs options.
  (define-syntax perform-when
    (lambda (form)
      (syntax-case form ()
        [(_ enabled? [key] params body more ...)
         #'(perform-when enabled? [key #f #f] params body more ...)]
        [(_ enabled? [key timeout] params body more ...)
         #'(perform-when enabled? [key timeout #f] params body more ...)]
        [(_ enabled? [key timeout lane] (report stopped?) body more ...)
         (and (identifier? #'report) (identifier? #'stopped?)
              (not (bound-identifier=? #'report #'stopped?)))
         #'(let* ([active enabled?] [id key])
             (if active
                 (let* ([limit timeout] [queue lane])
                   (perform id (lambda (report stopped?) body more ...) limit queue))
                 (cancel id)))]
        [_ (syntax-violation 'perform-when
             "expected a condition, [key timeout lane] with optional timeout and lane, two worker parameters and a body" form)]))))
