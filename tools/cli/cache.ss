;; Only complete, validated groups of mutually dependent Chez objects can be
;; reused. A dependency's object identity matters as well as its source text.
(define cache? (not (equal? (env "MOI_CACHE") "off")))
(define written? #f)
(define (restore dir files)
  (let* ([stamp (path dir "hashes")] [hashes (and (file? stamp) (lines stamp))]
         [src (map (lambda (i) (path dir (number->string i))) (iota (length files)))])
    (and hashes (= (length hashes) (length src))
         (for-all (lambda (f h) (and (file? (safe! f)) (string-ci=? (hash-file f) h))) src hashes)
         (begin (for-each copy src files) (hash-strings hashes)))))
(define (store-group dir files)
  (scratch (parent dir) (lambda (temp)
    (let ([hashes (map (lambda (f i)
                    (let ([dest (path temp (number->string i))])
                      (copy f dest) (string-upcase (hash-file dest)))) files (iota (length files)))])
      (save (path temp "hashes") (join hashes "\n"))
      (when (dir? (safe! dir)) (rename-file dir (cat dir ".bad." (fresh))))
      (rename-file temp dir)
      (hash-strings hashes)))))
(define-record-type node (fields id source files deps sha input))
(define (compiler-workers stage missing args)
  (define owners (make-hashtable string-hash string=?))
  (define sizes (vector 0 0))
  (define groups (vector '() '()))
  (define jobs '())
  (define (start! i)
    (let* ([dir (path stage (format "job-~a" i))] [unit (path dir "imports.ss")])
      (save unit (cat "(import (chezscheme) " (join (vector-ref groups i) " ") ")"))
      (with-env "MOI_COMPILE_UNIT" unit
        (lambda () (set! jobs (cons (spawn args "") jobs))))))
  (when (and (> (length missing) 1) (not (equal? (env "MOI_JOBS") "1")))
    (for-each (lambda (n)
      (let* ([deps (unique (filter values (map (lambda (k) (hashtable-ref owners k #f)) (node-deps n))))]
             [i (cond [(null? deps) (if (> (vector-ref sizes 0) (vector-ref sizes 1)) 1 0)]
                      [(null? (cdr deps)) (car deps)] [else -1])])
        (hashtable-set! owners (node-id n) i)
        (when (>= i 0)
          (vector-set! sizes i (+ (vector-ref sizes i) (size (node-source n))))
          (vector-set! groups i (cons (cat "(only (" (replace (node-id n) "/" " ") "))") (vector-ref groups i))))))
      missing)
    (unless (null? (vector-ref groups 1))
      (dynamic-wind void (lambda () (start! 0) (start! 1))
        (lambda ()
          (let ([codes (map (lambda (p) (wait-job p 1)) jobs)])
            (ensure (for-all zero? codes) "A library compiler failed. See the Scheme diagnostic above."))))
      (trace "Parallel libraries ~a + ~a" (length (vector-ref groups 0)) (length (vector-ref groups 1))))))
(define (compile-cached stage source assets config profile arguments)
  (define cache (under root (path "build/cache" profile)))
  (define args (append (list scheme "--script" "tools/compile.ss") arguments))
  (define plan (path stage "plan.json"))
  (define profile-id (delay
    (hash-strings (append (list "2" machine-name profile machine)
      (map hash-file
        (append (list scheme (path chez machine-name "boot" machine-name "scheme.boot") (path boot "petite.boot")
          "tools/plan.ss" "tools/compile-settings.ss" "tools/compile.ss" "tools/gui.ss"
          "tools/package-imports.ss" "tools/language.ss" "scheme/moi/private/vocabulary.ss")
          (opt windows? (path bin "csv1041.dll")) (opt (not (equal? patch "host")) patch)))))))
  (define project-key (hash-strings (list source (env "MOI_NATIVE_NAMES" "") (env "MOI_ASSET_NAMES" "") (env "MOI_BUILD_SETTINGS" "")
                                         (json:stringify config))))
  (define entry (hash-file source))
  (define (parse-node p)
    (let* ([s (absolute (ref p "source") root)] [out (slashes (ref p "object"))] [id (ref p "id")]
           [local? (starts? out (path stage "app/"))] [sha (hash-file s)])
      (ensure (starts? out (cat stage "/")) "Unexpected compiler output ~a" out)
      (mkdirs (parent out))
      (make-node id s (append (list out (cat (stem out) ".wpo"))
                             (opt (not (equal? patch "host")) (cat (stem out) "." machine-name)))
                 (array p "deps") sha
                 (hash-strings (list (force profile-id) (cond [local? project-key]
                         [(equal? s (path root "scheme/moi/build.sls")) (env "MOI_BUILD_SETTINGS" "")]
                         [else "framework"]) id sha)))))
  (define built (make-hashtable string-hash string=?))
  (define (key n)
    (let ([deps (map (lambda (k) (hashtable-ref built k #f)) (node-deps n))])
      (and (for-all values deps) (hash-strings (cons (node-input n) deps)))))
  (define (reuse n)
    (let* ([k (key n)] [h (and k (restore (under cache (path "libs" k)) (node-files n)))])
      (and h (begin (hashtable-set! built (node-id n) (cat k h)) #t))))
  (when cache? (apply run scheme "--libdirs" "scheme" "--script" "tools/plan.ss" arguments))
  (if (not (file? plan)) (begin (trace "Scheme cache bypassed") (apply run args))
      (let* ([nodes (map parse-node (vector->list (read-json plan)))]
             [program (under cache (path "programs" (hash-strings (append (list (force profile-id) project-key entry)
                                                                       (map node-input nodes)))))]
             [pair (list (path stage "modules.txt") (path assets "app.boot"))]
             [base (under cache (path "petite" (force profile-id)))]
             [petite (list (path assets "petite.boot"))]
             [outputs (if release? pair (append pair petite))]
             [link? (not (memq action '(check prepare)))]
             [cached? (and release? (restore base petite))])
        (when cached?
          (trace "Reused Petite boot")
          (set-car! (list-tail args 7) ""))
        (if (and link? (or (not release?) cached?) (restore program outputs))
            (trace "Scheme libraries skipped ~a, compile 0\nReused Scheme boot files" (length nodes))
            (let ([missing (reverse (fold-left (lambda (out n) (if (reuse n) out (cons n out))) '() nodes))])
              (trace "Scheme libraries reused ~a, compile ~a" (hashtable-size built) (length missing))
              (compiler-workers stage missing args)
              (apply run args)
              (ensure (equal? entry (hash-file source)) "Entry changed during compilation. Retry the build.")
              (for-each (lambda (n) (ensure (equal? (node-sha n) (hash-file (node-source n)))
                                     "Changed during compilation ~a" (node-source n))) nodes)
              (for-each (lambda (n)
                (let* ([k (key n)] [h (store-group (under cache (path "libs" k)) (node-files n))])
                  (hashtable-set! built (node-id n) (cat k h)))) missing)
              (when (and release? (not cached?)) (store-group base petite))
              (when link? (store-group program outputs) (set! written? #t)))))))
