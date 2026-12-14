;; The CLI supplies validated package namespaces, never project code.
(define (write-plugin-imports port)
  (define (emit variable prefix)
    (let ([input (open-input-string (or (getenv variable) ""))]
          [imports (library-list)])
      (let loop ()
        (let ([name (read input)])
          (unless (eof-object? name)
            (when (exists (lambda (item) (eq? name (car item))) imports)
              (fprintf port "~a:~a\n" prefix name))
            (loop))))))
  (emit "MOI_NATIVE_NAMES" "plugin")
  (emit "MOI_ASSET_NAMES" "assets"))
