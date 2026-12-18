(import (chezscheme) (moi private braces) (prefix (moi json) json:))
(include "tools/editor/source.ss")
(include "tools/editor/frontend.ss")
(include "tools/editor/index.ss")
(include "tools/editor/protocol.ss")
(include "tools/editor/features.ss")
(include "tools/live/client.ss")
(include "tools/editor/live.ss")
(include "tools/editor/server.ss")

(define (report b issue)
  (let loop ([i 0] [line 1] [col 1])
    (cond
      [(>= i (issue-from issue))
       (printf "~a:~a:~a: ~a~%" (buffer-path b) line col (issue-message issue))]
      [(char=? #\newline (string-ref (buffer-text b) i)) (loop (+ i 1) (+ line 1) 1)]
      [else (loop (+ i 1) line (+ col 1))])))

(define (run-checks action path mode)
  (define paths (source-files (slashes path) '("moi")))
  (define failed #f)
  (when (null? paths) (error 'moi "no .moi files found" path))
  (for-each
    (lambda (path)
      (let* ([text (source-text path)] [b (read-buffer path text)]
             [issues (if (equal? action "lint") (diagnostics b) (buffer-errors b))])
        (cond
          [(pair? issues)
           (set! failed #t)
           (for-each (lambda (i) (report b i)) issues)]
          [(equal? action "fmt")
           (let ([new (format-buffer b)])
             (unless (equal? new text)
               (if (equal? mode "check")
                   (begin (set! failed #t) (printf "~a: formatting required~%" path))
                   (let ([again (read-buffer path new)])
                     (unless (and (null? (buffer-errors again))
                                  (equal? (map raw (buffer-forms b)) (map raw (buffer-forms again)))
                                  (equal? (format-buffer again) new))
                       (error 'fmt "formatting would change the program" path))
                     (call-with-port (open-file-output-port path (file-options no-fail))
                       (lambda (p) (put-bytevector p (string->utf8 new))))
                     (printf "Formatted ~a~%" path)))))])))
    paths)
  (exit (if failed 1 0)))

(if (equal? (command-line-arguments) '("lsp"))
    (serve (standard-input-port) (standard-output-port))
    (apply run-checks (command-line-arguments)))
