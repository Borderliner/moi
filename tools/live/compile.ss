(import (chezscheme))
;; Build one shared framework per development session. Its object files keep
;; the same library identities across updates. Only project code is relinked.
(define args (command-line-arguments))
(define patch (car args))
(define cache (cadr args))
(define source (caddr args))
(define work (cadddr args))
(define target (list-ref args 4))
(define (file leaf) (string-append work "/" leaf))
(define (entry)
  (let ([first (call-with-input-file source read)])
    (if (and (pair? first) (eq? (car first) 'import))
        source
        (let ([path (file "legacy.ss")])
          (call-with-output-file path
            (lambda (p)
              (write '(import (chezscheme) (moi) (moi android)) p)
              (newline p)
              (write `(let () (include ,source)) p)))
          path))))
(define (objects root entry)
  ;; Load dependencies before their consumers, independent of library-list order.
  (define seen (make-hashtable equal-hash equal?))
  (define paths '())
  (define (visit name)
    (unless (hashtable-contains? seen name)
      (hashtable-set! seen name #t)
      (let ([path (string-append root
                    (apply string-append (map (lambda (x) (format "/~a" x)) name)) ".so")])
        (when (file-exists? path)
          (for-each visit (library-requirements name (library-requirements-options import)))
          (set! paths (cons path paths))))))
  (for-each visit (library-list))
  (reverse (cons (file entry) paths)))
(unless (string=? patch "host") (load patch))
(parameterize ([compile-file-message #f] [compile-imported-libraries #t]
               [fasl-compressed #t] [compress-format 'gzip])
  (if (string=? source "host")
      (parameterize ([library-directories (list (cons "tools/live" cache) (cons "scheme" cache))])
        (compile-program "tools/live/host.ss" (file "host.so"))
        ;; Prepend the target compiler to the development boot image only.
        (apply make-boot-file target '("petite") (list-ref args 5) (objects cache "host.so")))
      (parameterize ([library-directories
                       (list cache (cons (path-parent source) (file "app")))])
        (compile-program (entry) (file "entry.so"))
        (when (member '(moi camera) (library-list))
          (call-with-output-file (file "camera") (lambda (_) (void))))
        (apply make-boot-file target '("petite") (objects (file "app") "entry.so")))))
