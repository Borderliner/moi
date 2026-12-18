;; Only import trusted SDK macros. An editor request must never load a
;; project's libraries, run its macro transformers or invoke application code.
(include "scheme/moi/private/vocabulary.ss")

(define (trusted-macro-import? spec)
  (and (list? spec) (pair? spec)
       (or (member spec '((moi ui) (moi test)))
           (and (memq (car spec) '(prefix rename only except))
                (pair? (cdr spec)) (trusted-macro-import? (cadr spec))))))

(define (editor-environment b)
  (define header (raw (imports b)))
  (define sets (if (and (list? header) (pair? header))
                   (application-imports "import" (cdr header)) '()))
  (copy-environment
    (apply environment
      '(only (chezscheme) quote quasiquote unquote unquote-splicing
             if cond case else => begin let let* letrec letrec* let-values let*-values
             and or when unless set! do guard parameterize)
      '(only (moi private language) moi-form)
      '(moi syntax)
      (filter trusted-macro-import? sets)) #t))

(define (expand-source a env)
  (expand (list 'moi-form a) env))

;; Each isolated expansion starts without the compile-time field properties
;; normally registered by an earlier form or imported model. Reconstruct only
;; the shapes used in a fields pattern. Never expand its default expressions.
(define (expand-with-shapes b a env)
  (define shapes '())
  (define (walk form)
    (unless (literal? form)
      (let* ([parts (children form)]
             [type (and (eq? (head form) 'fields) (nth parts 1))]
             [key (id type)])
        (when (and key (not (assoc key shapes)))
          (let ([d (lookup (bindings b) key)])
            (when (and (type? d) (for-all id (decl-fields d)))
              (set! shapes
                (cons (cons key (list* 'defstruct (raw type) (map raw (decl-fields d)))) shapes)))))
        (for-each walk parts))))
  (walk a)
  (unless (null? shapes)
    (expand (append (list 'begin) (map cdr shapes) (list (list 'moi-form a))) env)))

(define (frontend-issues b)
  (define header (imports b))
  (define lib (library-form b))
  (define (problem a m)
    (if (annotation? a) (make-issue (start a) (end a) m) (make-issue 0 0 m)))
  ;; Inspect only real imports after lowering aliases and nested selectors.
  ;; Immutable Scheme packages may still load the historical re-exports.
  (define (retired a)
    (let unwrap ([lib (car (application-imports "import" (list (raw a))))])
      (cond
        [(memq (car lib) '(only except rename prefix)) (unwrap (cadr lib))]
        [(assoc lib '(((moi container) . "moi/view") ((moi views) . "moi/ui")
                      ((moi container tree) . "moi/view/tree") ((moi ui tree) . "moi/view/tree")
                      ((moi-test) . "moi/test and moi/test/screen")))
         => (lambda (entry) (problem a (string-append "Retired import. Use " (cdr entry) ".")))]
        [else #f])))
  (define (diagnostic e fallback)
    (define (location x)
      (and x
           (let ([a (syntax->annotation x)])
             (and (annotation? a)
                  (equal? (source-file-descriptor-path
                            (source-object-sfd (annotation-source a))) (buffer-path b))
                  a))))
    (let ([at (and (syntax-violation? e)
                   (or (location (syntax-violation-subform e))
                       (location (syntax-violation-form e))))])
      (problem (or at fallback) (message e))))
  (cond
    [(not (equal? "moi" (path-extension (buffer-path b)))) (buffer-errors b)]
    [(and lib (not (eq? 'export (head (nth (children lib) 2)))))
     (list (problem lib "expected a library with export and import"))]
    [(and lib (pair? (cdr (buffer-forms b))))
     (list (problem (cadr (buffer-forms b)) "one library per file"))]
    [(not (eq? 'import (head header)))
     (if (pair? (buffer-errors b)) (buffer-errors b)
         (list (problem header "start with (import ...)")))]
    [else
     (guard (e [else (list (diagnostic e header))])
       (let ([env (editor-environment b)])
         (append (filter-map retired (cdr (children header)))
                 (filter-map
                   (lambda (a)
                     (guard (e [(equal? (message e) "expected a defstruct type") #f]
                               [else (diagnostic e a)])
                       (guard (missing [(equal? (message missing) "expected a defstruct type")
                                        (expand-with-shapes b a env)])
                         (expand-source a env))
                       #f))
                   (body b))
                 (buffer-errors b))))]))
