;; Read imports as data, including the .moi prelude. Leave nonstandard
;; headers, cycles and dynamic includes to the normal serial compiler.
(import (chezscheme) (prefix (moi json) json:))
(include "tools/compile-settings.ss")
(define seen (make-hashtable equal-hash equal?))
(define plan '())
(define (serial) (exit 0))
(define (safe-name? part)
  (and (symbol? part)
       (let ([s (symbol->string part)])
         (and (positive? (string-length s))
              (for-all (lambda (c) (or (char-alphabetic? c) (char-numeric? c)
                                       (memv c '(#\- #\_)))) (string->list s))))))
(define (dynamic? form)
  (and (pair? form)
       (not (memq (car form) '(quote syntax)))
       (or (memq (car form) '(include include-ci load load-library import))
           (dynamic? (car form)) (dynamic? (cdr form)))))
(define (imports header file)
  (unless (and (list? header) (eq? (car header) 'import)) (serial))
  (filter values
    (map visit-import
      (if (moi-file? file)
          (append application-prelude (application-imports file (cdr header)))
          (cdr header)))))
(define (visit-import spec)
  (case (car spec)
    [(only except rename prefix for library) (visit-import (cadr spec))]
    [(chezscheme scheme rnrs) #f]
    [else
     (unless (and (list? spec) (for-all safe-name? spec)) (serial))
     (let ([id (apply string-append
                 (cons (symbol->string (car spec))
                       (map (lambda (x) (string-append "/" (symbol->string x))) (cdr spec))))])
       (case (hashtable-ref seen spec #f)
         [(done) id]
         [(busy) (serial)]
         [else
          (hashtable-set! seen spec 'busy)
          (let-values ([(src obj found?)
                        (default-library-search-handler 'import spec sources
                          (cons '(".moi" . ".so") (library-extensions)))])
            (unless (and src (not found?)) (serial))
            (let ([form (call-with-input-file src read)])
              (unless (and (list? form) (eq? (car form) 'library) (equal? spec (cadr form))
                           (not (dynamic? (cddddr form)))) (serial))
              (let ([deps (imports (cadddr form) src)])
                (set! plan
                  (cons (json:object (cons "id" id) (cons "source" src)
                          (cons "object" obj) (cons "deps" (list->vector deps))) plan)))))
          (hashtable-set! seen spec 'done)
          id]))]))
(guard (c [else (serial)])
  (call-with-input-file source
    (lambda (p)
      (imports (read p) source)
      (let loop ()
        (let ([x (read p)])
          (unless (eof-object? x) (when (dynamic? x) (serial)) (loop))))))
  (call-with-output-file (output "plan.json")
    (lambda (p) (display (json:stringify (list->vector (reverse plan))) p))))
