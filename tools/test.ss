(import (chezscheme))
(include "tools/language.ss")
(define args (command-line-arguments))
(define work (car args))
(define source (cadr args))
(define (directory path) (cons path (string-append work "/lib")))
(parameterize ([compile-file-message #f]
               [compile-imported-libraries #t]
               [library-directories (map directory (cddr args))])
  (with-application-libraries work
    (lambda ()
      (if (moi-file? source)
          (load-program (application-entry source work))
          (load source)))))
