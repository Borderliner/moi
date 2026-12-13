(import (chezscheme))
(include "tools/package-imports.ss")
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

(define release? (and (= (length args) 11) (string=? (list-ref args 6) "production")))
(define sources (list (cons "scheme" (output "framework"))
                      (cons (path-parent source) (output "app"))))
(let ([libraries (getenv "MOI_LIBRARY_ROOT")])
  (when (and libraries (not (string=? libraries "")))
    (set! sources (append sources (list (cons libraries (output "app")))))))
(when release?
  ;; Keep user data out of generated Scheme source by writing a datum.
  (for-each (lambda (path) (mkdir (output path)))
            '("build" "build/moi" "build/moi/private"))
  (call-with-output-file (output "build/moi/private/build.sls")
    (lambda (port)
      (write `(library (moi private build)
                (export release-info namespace)
                (import (chezscheme))
                (define release-info
                  '((target . ,(list-ref args 7)) (id . ,(list-ref args 8)) (version . ,(list-ref args 9))))
                (define namespace ,(list-ref args 10))) port)))
  (set! sources (append (list (cons (output "build") (output "framework"))
                              (cons "tools/production" (output "framework"))) sources)))
(unless (string=? (car args) "host") (load (car args)))
(parameterize ([fasl-compressed #t] [compress-format 'gzip] [compress-level 'maximum]
               [compile-file-message #f] [compile-imported-libraries #t] [generate-wpo-files #t]
               [generate-inspector-information (and (not release?) (generate-inspector-information))]
               [library-directories sources])
  (compile-program entry (output "main.so"))
  ;; Let the native build include optional dependencies based on imports.
  (call-with-output-file (output "modules.txt")
    (lambda (p)
      (write-plugin-imports p)
      (when (member '(moi cinema) (library-list)) (display "cinema\n" p))
      (when (member '(moi playback) (library-list)) (display "playback\n" p))
      (when (member '(moi camera) (library-list)) (display "camera\n" p))
      (when (member '(moi private network) (library-list)) (display "network\n" p))
      (when (member '(moi database) (library-list)) (display "database\n" p)))
    'replace)
  (let ([external (compile-whole-program (output "main.wpo") (caddr args))])
    (unless (null? external)
      (error 'moi "libraries missing from the standalone application" external)))
  (let ([program (caddr args)])
    (when release?
      (strip-fasl-file program (output "stripped.so")
        (fasl-strip-options inspector-source profile-source source-annotations))
      (set! program (output "stripped.so")))
    (if (and release? (string=? (list-ref args 7) "windows"))
        (begin
          (compile-program "tools/gui.ss" (output "gui.so"))
          (make-boot-file (cadddr args) '("petite") (output "gui.so") program))
        (make-boot-file (cadddr args) '("petite") program)))
  (when (>= (length args) 6)
    (strip-fasl-file (list-ref args 4) (list-ref args 5)
      (fasl-strip-options inspector-source profile-source source-annotations))))
