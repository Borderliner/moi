(library (moi syntax)
  (export def defn fn doc bind if-let when-let -> ->> as->
          defstruct defmodel defview defevent defsignal defcomputed defmemo)
  (import (chezscheme) (only (moi private instrument) function-source) (only (moi state) define-model event-case)
          (only (moi view tree) define-component memo)
          (only (moi reactive) signal computed))

  ;; Properties follow lexical bindings across library boundaries and renames.
  ;; Reading documentation needs neither a runtime registry nor an eval.
  (define-syntax doc
    (lambda (form)
      (lambda (lookup)
        (syntax-case form ()
          [(_ id) (identifier? #'id)
           (datum->syntax #'id (lookup #'id #'doc))]))))

  (define-syntax def
    (lambda (form)
      (syntax-case form (fn)
        [(_ name text value) (and (identifier? #'name) (string? (syntax->datum #'text)))
         #'(begin (define name value) (define-property name doc text))]
        [(_ name (fn text args ...)) (string? (syntax->datum #'text))
         #'(def name text (fn args ...))]
        [(_ name value) (identifier? #'name) #'(define name value)]
        [_ (syntax-violation 'def "expected a name, optional docstring and value" form)])))
  (define-syntax defn
    (syntax-rules ()
      [(_ name args ...) (begin (def name (fn args ...)) (function-source name))]))

  ;; Preserve the cell as the public binding for updates, batching, watches
  ;; and inspection. Only a computed expression is deferred.
  (define-syntax defsignal
    (lambda (form)
      (syntax-case form ()
        [(_ name initial) (identifier? #'name)
         #'(def name (signal initial 'name))]
        [(_ name text initial) (and (identifier? #'name) (string? (syntax->datum #'text)))
         #'(def name text (signal initial 'name))]
        [_ (syntax-violation 'defsignal "expected a name, optional docstring and initial value" form)])))
  (define-syntax defcomputed
    (lambda (form)
      (syntax-case form ()
        [(_ name expr) (identifier? #'name)
         #'(def name (computed (lambda () expr) 'name))]
        [(_ name text expr) (and (identifier? #'name) (string? (syntax->datum #'text)))
         #'(def name text (computed (lambda () expr) 'name))]
        [_ (syntax-violation 'defcomputed "expected a name, optional docstring and expression" form)])))

  ;; Register the original accessors, not names reconstructed at the match
  ;; site. Local variables cannot redirect field reads. Both declarations
  ;; share the same pattern metadata but retain their own constructors.
  (define-syntax field-info
    (lambda (form)
      (syntax-case form ()
        [(_ kind name field ...)
         (and (identifier? #'name) (for-all identifier? (syntax->list #'(field ...))))
         (let* ([base (symbol->string (syntax->datum #'name))]
                [keys (syntax->datum #'(field ...))]
                [id (lambda (suffix)
                      (datum->syntax #'name (string->symbol (string-append base suffix))))])
           (let loop ([xs keys])
             (unless (null? xs)
               (when (memq (car xs) (cdr xs))
                 (syntax-violation 'defstruct "duplicate field" form))
               (loop (cdr xs))))
           ;; Keep the type identifier private while preserving the name
           ;; Chez reports to the inspector and hot-reload migration.
           (with-syntax ([type (datum->syntax #'field-info (syntax->datum #'name))]
                         [pred (id "?")]
                         [(getter ...) (map (lambda (f) (id (string-append "-" (symbol->string f)))) keys)])
             (with-syntax ([declare
                            (if (eq? 'struct (syntax->datum #'kind))
                                #'(define-record-type (type name pred)
                                    (fields (immutable field getter) ...))
                                #'(begin))])
               #'(begin
                   declare
                   (define-property name field-info
                     (list (cons 'field #'getter) ...))))))]
        [_ (syntax-violation 'field-info "expected a type name and distinct field names" form)])))

  (define-syntax defstruct
    (syntax-rules ()
      [(_ name (field ...)) (field-info struct name field ...)]))
  (define-syntax defmodel
    (syntax-rules ()
      [(_ name [field value] ...)
       (begin (define-model name [field value] ...)
              (field-info model name field ...))]))
  (define-syntax defview
    (syntax-rules ()
      [(_ name (arg ...) body ...) (define-component (name arg ...) body ...)]))
  (define-syntax defmemo
    (lambda (form)
      (syntax-case form ()
        [(_ name text args body more ...)
         (and (identifier? #'name) (string? (syntax->datum #'text)))
         #'(begin (defmemo name args body more ...) (define-property name doc text))]
        [(_ name (arg ...) body more ...)
         (identifier? #'name)
         (with-syntax ([(input ...)
                        (map (lambda (a)
                               (syntax-case a ()
                                 [id (identifier? #'id) #'id]
                                 [(id default) (identifier? #'id) #'id]
                                 [_ (syntax-violation 'defmemo "expected a parameter or [parameter default]" form a)]))
                             (syntax->list #'(arg ...)))])
           ;; A caller can override the default key with keyed or each.
           ;; Switching components at that key must discard the old builder
           ;; even when both components have identical argument values.
           #'(begin
               (define identity (gensym))
               (define-component (name arg ...)
                 (memo 'name (list identity input ...) (lambda () body more ...)))))]
        [_ (syntax-violation 'defmemo "expected a name, optional docstring, parameters and a view body" form)])))
  (define-syntax defevent
    (syntax-rules ()
      [(_ name (state message) clause ...)
       (define (name state message) (event-case message clause ...))]))

  (define (check-shape kind value n rest?)
    (let ([size (case kind
                  [(list) (and (list? value) (length value))]
                  [(vector) (and (vector? value) (vector-length value))])])
      (unless (and size (if rest? (>= size n) (= size n)))
        (assertion-violation 'bind "wrong sequence type or length" kind n value))))

  ;; & is contextual. No reader changes or bindings for pattern tags.
  (meta define (split-rest who form items)
    (let loop ([xs items] [args '()])
      (cond
        [(null? xs) (values (reverse args) #f)]
        [(eq? '& (syntax->datum (car xs)))
         (unless (= 2 (length xs))
           (syntax-violation who "expected a single pattern after &" form))
         (values (reverse args) (cadr xs))]
        [else (loop (cdr xs) (cons (car xs) args))])))

  ;; Extract into fresh temporaries before introducing any user bindings.
  ;; This also keeps each argument and nested source expression single-use.
  (define-syntax bind-patterns
    (lambda (form)
      (lambda (lookup)
        (define steps '())
        (define names '())
        (define (save expr)
          (let ([tmp (car (generate-temporaries '(value)))])
            (set! steps (cons #`[#,tmp #,expr] steps))
            tmp))
        (define (sequence kind items src)
          (let-values ([(args rest) (split-rest 'bind form items)])
            (let ([n (length args)])
              (save #`(check-shape '#,(datum->syntax #'bind kind) #,src #,n #,(and rest #t)))
              (let loop ([args args] [tail src] [i 0])
                (cond
                  [(pair? args)
                   (if (eq? kind 'vector)
                       (begin (walk (car args) (save #`(vector-ref #,src #,i)))
                              (loop (cdr args) src (+ i 1)))
                       (begin (walk (car args) (save #`(car #,tail)))
                              (loop (cdr args) (if (or rest (pair? (cdr args)))
                                                  (save #`(cdr #,tail)) tail)
                                    (+ i 1))))]
                  [rest (walk rest (if (eq? kind 'vector)
                                       (save #`(vector-copy #,src #,n (- (vector-length #,src) #,n)))
                                       tail))])))))
        (define (fields type specs src)
          (let ([table (and (identifier? type) (lookup type #'field-info))])
            (unless table (syntax-violation 'bind "expected a defmodel or defstruct type" form type))
            (for-each
              (lambda (spec)
                (define (field id pat)
                  (let ([entry (assq (syntax->datum id) table)])
                    (unless entry (syntax-violation 'bind "unknown field" form id))
                    (walk pat (save #`(#,(cdr entry) #,src)))))
                (syntax-case spec ()
                  [key (identifier? #'key) (field #'key #'key)]
                  [(key marker pat)
                   (and (identifier? #'key) (eq? 'as (syntax->datum #'marker)))
                   (field #'key #'pat)]
                  [(key pat) (identifier? #'key) (field #'key #'pat)]
                  [_ (syntax-violation 'bind "expected field or [field as pattern]" form spec)]))
              specs)))
        (define (walk pat src)
          (syntax-case pat ()
            [id (identifier? #'id)
             (unless (eq? '_ (syntax->datum pat))
               (when (eq? '& (syntax->datum pat)) (syntax-violation 'bind "unexpected &" form pat))
               (when (exists (lambda (pair) (bound-identifier=? pat (car pair))) names)
                 (syntax-violation 'bind "duplicate binding" form pat))
               (set! names (cons (list pat src) names)))]
            [(tag item ...) (memq (syntax->datum #'tag) '(list vector))
             (sequence (syntax->datum #'tag) (syntax->list #'(item ...)) src)]
            [(tag type spec more ...) (eq? 'fields (syntax->datum #'tag))
             (fields #'type (syntax->list #'(spec more ...)) src)]
            [_ (syntax-violation 'bind "expected identifier, list, vector or fields pattern" form pat)]))
        (syntax-case form ()
          [(_ ([pat expr] ...) first body ...)
           (begin
             (for-each (lambda (p e) (walk p (save e)))
                       (syntax->list #'(pat ...)) (syntax->list #'(expr ...)))
             (with-syntax ([(step ...) (reverse steps)] [(binding ...) names])
               #'(let* (step ...) (let (binding ...) first body ...))))]))))

  (define-syntax bind
    (syntax-rules ()
      [(_ () first more ...) (let () first more ...)]
      [(_ ([pat expr] rest ...) first more ...)
       (bind-patterns ([pat expr]) (bind (rest ...) first more ...))]))
  (define-syntax if-let
    (syntax-rules ()
      [(_ [pat expr] yes no)
       (let ([v expr]) (if v (bind ([pat v]) yes) no))]))
  (define-syntax when-let
    (syntax-rules ()
      [(_ [pat expr] first more ...)
       (if-let [pat expr] (let () first more ...) (void))]))

  ;; An explicit case marker distinguishes clauses from nested parameters
  ;; even though Chez reads brackets and parentheses identically.
  (define-syntax fn
    (lambda (form)
      (define sizes '())
      (define minimum #f)
      (define (clause part)
        (syntax-case part ()
          [((arg ...) first more ...)
           (let-values ([(args rest) (split-rest 'fn form (syntax->list #'(arg ...)))])
             (let ([n (length args)])
               (when (or (memv n sizes) (and minimum (or rest (>= n minimum)))
                         (and rest (exists (lambda (k) (>= k n)) sizes)))
                 (syntax-violation 'fn "overlapping arities" form part))
               (if rest (set! minimum n) (set! sizes (cons n sizes)))
               (with-syntax ([(tmp ...) (generate-temporaries args)] [(pat ...) args] [tail rest])
                 (if rest
                     #'[(tmp ... . extras) (bind-patterns ([pat tmp] ... [tail extras]) first more ...)]
                     #'[(tmp ...) (bind-patterns ([pat tmp] ...) first more ...)]))))]
          [_ (syntax-violation 'fn "expected a parameter list and body" form part)]))
      (syntax-case form (case)
        [(_ text args ...) (string? (syntax->datum #'text)) #'(fn args ...)]
        [(_ case first more ...)
         (with-syntax ([(part ...) (map clause (syntax->list #'(first more ...)))])
           #'(case-lambda part ...))]
        [(_ args body ...)
         (with-syntax ([part (clause #'(args body ...))]) #'(case-lambda part))])))

  (define-syntax ->
    (syntax-rules ()
      [(_ x) x]
      [(_ x (f a ...) more ...) (let ([v x]) (-> (f v a ...) more ...))]
      [(_ x f more ...) (-> x (f) more ...)]))
  (define-syntax ->>
    (syntax-rules ()
      [(_ x) x]
      [(_ x (f a ...) more ...) (let ([v x]) (->> (f a ... v) more ...))]
      [(_ x f more ...) (->> x (f) more ...)]))
  (define-syntax as->
    (syntax-rules ()
      [(_ x id) x]
      [(_ x id expr more ...) (let ([id x]) (as-> expr id more ...))])))
