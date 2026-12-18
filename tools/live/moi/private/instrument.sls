(library (moi private instrument)
  (export project-clip map-clip define-control mark-control bind-tree! bind-layout! node-sites node-limits
          define-owner with-owner keep-owner preserve-form function-source define-painter painter-site
          with-paint-node region-sink mark-region note-paint paint-sink)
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
  (define (node-sites node) (origin node 'origin))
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
  ;; A temporary definition is compiled from a private copy. Report its
  ;; editor path, with coordinates in the temporarily edited text.
  (meta define live-paths
    (let ([s (getenv "MOI_LIVE_SOURCES")])
      (if (and s (not (string=? s ""))) (read (open-input-string s)) '())))
  (meta define (location source kind name)
    (and source
      (call-with-values
        (lambda () (locate-source-object-source source #t #t))
        (case-lambda
          [(file line col)
           (let ([p (find (lambda (p) (equal? file (cdr p))) live-paths)])
             (list (if p (car p) file) line col (symbol->string kind) name))]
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
    (fold-right (lambda (site el) (stamp el 'origin (append site (list (owner))))) value sites))
  (define (invoke-view sites proc . args)
    (let* ([el (apply proc args)] [site (first-site el)])
      ;; A modifier forwarding an existing element did not create it.
      (if (and site (exists (lambda (arg) (eq? site (first-site arg))) args))
          el
          (attach sites el))))
  (meta define (mark-control form expr)
    (let ([path (sites form 'control)])
      (if (null? path) expr #`(attach '#,path #,expr))))
  ;; Record named painter definitions on the lexical binding. No runtime
  ;; registry of application closures is needed, even across hot reloads.
  (define-syntax function-source
    (lambda (form)
      (syntax-case form ()
        [(_ id)
         (let ([site (location (span #'id) 'painter (symbol->string (syntax->datum #'id)))])
           #`(define-property id function-source '#,site))])))
  (define-syntax define-painter
    (syntax-rules ()
      [(_ (id arg ...) painter control? body)
       (begin
         (define (proc arg ...) body)
         (define-syntax id
           (lambda (stx)
             (lambda (lookup)
               (syntax-case stx ()
                 [(tag arg ...)
                  (let* ([direct? (identifier? #'painter)]
                         [site (or (and direct? (lookup #'painter #'function-source))
                                   (location (or (span #'painter) (span stx)) 'painter
                                     (if direct? (symbol->string (syntax->datum #'painter)) "inline")))]
                         [expr #'(proc arg ...)]
                         [el (if control? (mark-control stx expr) expr)])
                    (if site #`(set-painter '#,site #,el) el))]
                 [tag (identifier? #'tag) #'proc]
                 [(_ . args) #'(proc . args)])))))]))
  (define (set-painter site el)
    (stamp el 'painter-site (append site (list (owner)))))
  (define (painter-site node) (origin node 'painter-site))

  (define paint-node (make-parameter #f))
  (define paint-sink (make-parameter #f))
  (define (note-paint opacity)
    (when (and (paint-node) (paint-sink) (positive? opacity))
      ((paint-sink) (paint-node))))
  (define region-sink (make-parameter #f))
  (define-syntax with-paint-node
    (syntax-rules () [(_ n expr) (parameterize ([paint-node n]) expr)]))
  (meta define (mark-region form inputs body)
    (let ([path (sites form 'region)])
      #`(begin
          (when (and (paint-node) (region-sink))
            ((region-sink) (paint-node) '#,(and (pair? path) (car path)) . #,inputs))
          #,body)))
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
