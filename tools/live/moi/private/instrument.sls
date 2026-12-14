(library (moi private instrument)
  (export project-clip map-clip define-control mark-control bind-tree! bind-layout! node-site node-limits)
  (import (chezscheme))
  ;; The tree owns its private records. Keep dev-only access out of its API.
  (define map-clip (make-parameter values))
  (define (project-clip b) ((map-clip) b))
  (define stamp #f)
  (define origin #f)
  (define limits #f)
  (define axes #f)
  (define (bind-layout! describe) (set! axes describe))
  (define (bind-tree! put get size)
    (set! stamp put) (set! origin get) (set! limits size))
  (define (node-site node) (origin node))
  (define (node-limits node) (axes (limits node)))
  (define (at site element) (stamp element site))

  ;; Preserve the identifier's reader annotation through prefix/rename and
  ;; view expansion. A generated form or REPL expression can lack a location.
  (meta define (mark-control tag expr)
    (let ([a (and (identifier? tag) (syntax->annotation tag))])
      (if (annotation? a)
          (call-with-values
            (lambda () (locate-source-object-source (annotation-source a) #t #t))
            (case-lambda
              [(file line col) #`(at '#,(list file line col) #,expr)]
              [() expr]))
          expr)))

  ;; Intercept only calls the expander resolves to an actual constructor.
  ;; A bare identifier remains the original first-class procedure, including
  ;; in higher-order uses such as (apply row ...).
  (define-syntax define-control
    (syntax-rules ()
      [(_ (id . args) body ...) (define-control id (lambda args body ...))]
      [(_ id expression)
       (begin
         (define proc expression)
         (define-syntax id
           (lambda (stx)
             (syntax-case stx ()
               [(tag . args) (mark-control #'tag #'(proc . args))]
               [tag (identifier? #'tag) #'proc]))))])))
