(import (chezscheme))
(define args (command-line-arguments))
(define source (cadr args))
(define work (path-parent (caddr args)))
(define (output file) (string-append work "/" file))

;; A 0.1 script can still use the original unqualified procedures. Keep the
;; source filename for diagnostics and never splice framework code into it.
(define entry
  (let ([first (call-with-input-file source read)])
    (if (and (pair? first) (eq? (car first) 'import))
        source
        (let ([path (output "legacy.ss")])
          (call-with-output-file path
            (lambda (port)
              (write '(import (chezscheme) (moi) (moi android)) port)
              (newline port)
              (write `(let () (include ,source)) port))
            'replace)
          path))))

(unless (string=? (car args) "host") (load (car args)))
(parameterize ([fasl-compressed #t] [compress-format 'gzip] [compress-level 'maximum]
               [compile-file-message #f] [compile-imported-libraries #t] [generate-wpo-files #t]
               [library-directories
                (list (cons "scheme" (output "framework"))
                      (cons (path-parent source) (output "app")))])
  (compile-program entry (output "main.so"))
  ;; Let the native build include optional dependencies based on imports.
  (call-with-output-file (output "modules.txt")
    (lambda (p)
      (when (member '(moi camera) (library-list)) (display "camera\n" p))
      (when (member '(moi private network) (library-list)) (display "network\n" p))
      (when (member '(moi database) (library-list)) (display "database\n" p)))
    'replace)
  (let ([external (compile-whole-program (output "main.wpo") (caddr args))])
    (unless (null? external)
      (error 'moi "libraries missing from the standalone application" external)))
  (if (member "windows-gui" (list-tail args 4))
      (begin
        (compile-program "tools/gui.ss" (output "gui.so"))
        (make-boot-file (cadddr args) '("petite") (output "gui.so") (caddr args)))
      (make-boot-file (cadddr args) '("petite") (caddr args)))
  (when (>= (length args) 6)
    (strip-fasl-file (list-ref args 4) (list-ref args 5)
      (fasl-strip-options inspector-source profile-source source-annotations))))
