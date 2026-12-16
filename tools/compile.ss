(import (chezscheme))
(include "tools/package-imports.ss")
(include "tools/compile-settings.ss")
(define unit (let ([s (getenv "MOI_COMPILE_UNIT")]) (and s (not (string=? s "")) s)))
(define scratch (if unit (path-parent unit) work))
(define entry (or unit (application-entry source work)))
;; Keep the conventional boot format for cross-compiled Android kernels.
(define native-boot? (and release? (member (list-ref args 7) '("windows" "linux" "macos"))))
(unless (string=? (car args) "host") (load (car args)))
(define-syntax timed
  (syntax-rules ()
    [(_ label expression)
     (if (getenv "MOI_BUILD_TRACE")
         (let* ([start (real-time)] [result expression])
           (printf "~a ~a ms\n" label (- (real-time) start))
           result)
         expression)]))
;; Object and whole-program intermediates are local. Spend compression
;; time on the two boot files that actually go into a release.
(parameterize ([fasl-compressed #t] [compress-format (if release? 'lz4 'gzip)]
               [compress-level (if release? 'minimum 'maximum)]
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
      (when (member '(moi notifications) (library-list)) (display "notifications\n" p))
      (when (member '(moi media-session) (library-list))
        (display "session\n" p))
      (when (member '(moi camera) (library-list)) (display "camera\n" p))
      (when (member '(moi gamepad) (library-list)) (display "gamepad\n" p))
      (when (member '(moi private network) (library-list)) (display "network\n" p))
      (when (member '(moi database) (library-list)) (display "database\n" p)))
    'replace)
  (let ([external (timed "Whole program" (compile-whole-program (output "main.wpo") (caddr args)))])
    (unless (null? external)
      (error 'moi "libraries missing from the standalone application" external)))
  (when release?
    (compress-level 'medium)
    ;; Android stores the boot assets directly in the APK. Keep their gzip
    ;; compression while the Windows images are compressed again by ZIP.
    (unless native-boot? (compress-format 'gzip)))
  (let ([program (caddr args)] [app (if native-boot? (output "linked.boot") (cadddr args))])
    (when release?
      (strip-fasl-file program (output "stripped.so")
        (fasl-strip-options inspector-source profile-source source-annotations))
      (set! program (output "stripped.so")))
    (if (and native-boot? (string=? (list-ref args 7) "windows"))
        (begin
          (compile-program "tools/gui.ss" (output "gui.so"))
          (make-boot-file app '("petite") (output "gui.so") program))
        (make-boot-file app '("petite") program))
    (when native-boot?
      (timed "Application boot" (vfasl-convert-file app (cadddr args) '("petite")))))
  (when (and (>= (length args) 6) (not (string=? (list-ref args 4) "")))
    (let ([base (if native-boot? (output "base.boot") (list-ref args 5))])
      (strip-fasl-file (list-ref args 4) base
        (fasl-strip-options inspector-source profile-source source-annotations))
      (when native-boot?
        (timed "Petite boot" (vfasl-convert-file base (list-ref args 5) '()))))))
