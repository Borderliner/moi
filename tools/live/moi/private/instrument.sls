(library (moi private instrument)
  (export project-clip map-clip define-control mark-control bind-tree! bind-layout! node-sites node-limits
          define-owner with-owner keep-owner preserve-form)
  (import (chezscheme))
  ;; The tree owns its private records. Keep dev-only access out of its API.
  (define map-clip (make-parameter values))
  (define (project-clip b) ((map-clip) b))
  (define stamp #f)
  (define origin #f)
  (define first-site #f)
  (define limits #f)
  (define axes #f)
  (define (bind-layout! describe) (set! axes describe))
  (define (bind-tree! put get first size)
    (set! stamp put) (set! origin get) (set! first-site first) (set! limits size))
  (define (node-sites node) (origin node))
  (define (node-limits node) (axes (limits node)))

  ;; A deferred row or memo body may run long after the component returned.
  (define owner (make-parameter #f))
  (define-syntax with-owner
    (syntax-rules () [(_ name expr) (parameterize ([owner (symbol->string 'name)]) expr)]))
  (define (keep-owner build)
    (let ([name (owner)])
      (lambda args (parameterize ([owner name]) (apply build args)))))

  ;; Rebuilt lists in the .moi frontend otherwise lose the invocation span.
  ;; Keep each rewritten child syntax object intact (including its marks).
  (meta define (preserve-form form result)
    (let ([a (syntax->annotation form)])
      (if (annotation? a)
          (syntax-case result ()
            [(head . tail)
             (make-annotation (cons #'head #'tail) (annotation-source a) (syntax->datum result))])
          result)))
  (meta define (span x)
    (let ([a (syntax->annotation x)]) (and (annotation? a) (annotation-source a))))
  (meta define (location source kind name)
    (and source
      (call-with-values
        (lambda () (locate-source-object-source source #t #t))
        (case-lambda
          [(file line col) (list file line col (symbol->string kind) name)]
          [() #f]))))
  ;; For an introduced identifier, Chez attaches the invocation to the
  ;; enclosing form and the macro template to the identifier itself.
  (meta define (sites form kind)
    (syntax-case form ()
      [(tag . args)
       (let* ([head (span #'tag)] [whole (span form)]
              [name (symbol->string (syntax->datum #'tag))]
              [generated? (and whole
                            (not (and head (eq? (source-object-sfd head) (source-object-sfd whole))
                                      (<= (source-object-bfp whole) (source-object-bfp head))
                                      (< (source-object-bfp head) (source-object-efp whole)))))]
              [call (and generated? (location whole 'macro name))]
              [definition (location head kind name)])
         (filter values (list call definition)))]))
  (define (attach sites value)
    (fold-right (lambda (site el) (stamp el (append site (list (owner))))) value sites))
  (define (invoke-view sites proc . args)
    (let* ([el (apply proc args)] [site (first-site el)])
      ;; A modifier forwarding an existing element did not create it.
      (if (and site (exists (lambda (arg) (eq? site (first-site arg))) args))
          el
          (attach sites el))))
  (meta define (mark-control form expr)
    (let ([path (sites form 'control)])
      (if (null? path) expr #`(attach '#,path #,expr))))
  ;; A bare identifier remains the original first-class procedure.
  (define-syntax define-control
    (syntax-rules ()
      [(_ (id . args) body ...) (define-control id (lambda args body ...))]
      [(_ id expression)
       (begin
         (define proc expression)
         (define-syntax id
           (lambda (stx)
             (syntax-case stx ()
               [(tag . args) (mark-control stx #'(proc . args))]
               [tag (identifier? #'tag) #'proc]))))]))
  (define-syntax define-owner
    (syntax-rules ()
      [(_ id expression)
       (begin
         (define proc expression)
         (define-syntax id
           (lambda (stx)
             (syntax-case stx ()
               [(tag . args) #`(invoke-view '#,(sites stx 'component) proc . args)]
               [tag (identifier? #'tag) #'proc]))))])))
