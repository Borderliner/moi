;; Keep the native set consistent across production, development and reloads.
;; The CLI supplies validated package namespaces, never project code.
(define (write-plugin-imports port)
  (let ([input (open-input-string (or (getenv "MOI_NATIVE_NAMES") ""))]
        [imports (library-list)])
    (let loop ()
      (let ([name (read input)])
        (unless (eof-object? name)
          (when (exists (lambda (item) (eq? name (car item))) imports)
            (fprintf port "plugin:~a\n" name))
          (loop))))))
