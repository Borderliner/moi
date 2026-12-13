(library (day store)
  (export load-tasks store-tasks!)
  (import (chezscheme) (day model))

  (define (read-state path day)
    (guard (e [else #f])
      (let ([p (open-input-file path)])
        (dynamic-wind void
          (lambda ()
            (let ([s (decode day (read p))])
              (and (eof-object? (read p)) s)))
          (lambda () (close-input-port p))))))

  ;; Keep the last valid revision through an interrupted save. Never rotate
  ;; a broken primary over a working backup or reset a damaged collection.
  (define (load-tasks path day)
    (let ([backup (string-append path ".prev")])
      (or (read-state path day)
          (read-state backup day)
          (if (or (file-exists? path) (file-exists? backup))
              (error 'daybreak "Cannot read saved tasks")
              (let ([s (make-state day)])
                (store-tasks! path s)
                s)))))

  (define (store-tasks! path state)
    (let ([tmp (string-append path ".new")] [backup (string-append path ".prev")])
      (call-with-output-file tmp
        (lambda (p) (write (encode state) p) (newline p)) 'replace)
      (when (file-exists? path)
        (cond [(read-state path (plan-today state))
               (when (file-exists? backup) (delete-file backup))
               (rename-file path backup)]
              [(read-state backup (plan-today state)) (delete-file path)]
              [else (error 'daybreak "Cannot replace damaged data")]))
      (rename-file tmp path))))
