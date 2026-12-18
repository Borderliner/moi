(import (chezscheme))
(include "tools/language.ss")
(define args (command-line-arguments))
(define work (car args))
(define source (cadr args))
(define project? (equal? (caddr args) "--project-tests"))
(define (directory path) (cons path (string-append work "/lib")))
(parameterize ([compile-file-message #f]
               [compile-imported-libraries #t]
               [library-directories (map directory (if project? (cddddr args) (cddr args)))])
  (define (execute)
    (if (moi-file? source)
        (load-program (application-entry source work))
        (load source)))
  (with-application-libraries work
    (lambda ()
      (if project?
          (let* ([runner (eval 'run-file (environment '(moi private test-runner)))]
                 [counts (runner (cadddr args) execute)])
            (call-with-output-file (string-append work "/counts")
              (lambda (port) (write counts port))))
          (execute)))))
