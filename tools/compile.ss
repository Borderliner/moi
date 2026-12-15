(import (chezscheme))
(include "tools/package-imports.ss")
(include "tools/compile-settings.ss")
(define unit (getenv "MOI_COMPILE_UNIT"))
(define scratch (if unit (path-parent unit) work))
(define entry (or unit (application-entry source work)))
(unless (string=? (car args) "host") (load (car args)))
(parameterize ([fasl-compressed #t] [compress-format 'gzip] [compress-level 'maximum]
               [compile-file-message #f] [compile-imported-libraries #t] [generate-wpo-files #t]
               [generate-inspector-information (and (not release?) (generate-inspector-information))]
               [library-directories sources]
               ;; The only objects in these fresh directories were validated by
               ;; digest or compiled in this build. Staged .moi headers have
               ;; ephemeral filenames and cannot be compared by timestamp.
               [library-search-handler
                 (lambda (who name dirs exts)
                   (let-values ([(src obj found?) (default-library-search-handler who name dirs exts)])
                     (values (and (not found?) src) obj found?)))])
  (with-application-libraries scratch
    (lambda () (compile-program entry (string-append scratch "/main.so"))))
  (when unit (exit 0))
  ;; Let the native build include optional dependencies based on imports.
  (call-with-output-file (output "modules.txt")
    (lambda (p)
      (write-plugin-imports p)
      (when (member '(moi playback) (library-list)) (display "playback\n" p))
      (when (member '(moi camera) (library-list)) (display "camera\n" p))
      (when (member '(moi gamepad) (library-list)) (display "gamepad\n" p))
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
