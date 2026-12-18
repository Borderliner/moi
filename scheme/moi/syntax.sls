(library (moi syntax)
  (export def defn fn doc bind if-let when-let -> ->> as->
          defstruct defview defevent match defsignal defcomputed defmemo)
  (import (chezscheme) (only (moi private instrument) function-source)
          (moi private records) (only (moi private patterns) match-value match-message)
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

  (define-syntax defstruct
    (syntax-rules ()
      [(_ name spec ...) (define-struct name spec ...)]))
  ;; A view with one statically known, unkeyed UI root can accept a slot
  ;; directly in its constructor. Keep the public procedure and its arity.
  ;; Never override an explicit key, a forwarded element or a memo cache.
  (define-syntax static-view
    (lambda (form)
      (lambda (lookup)
        (syntax-case form ()
          [(_ name (param ...) (input ...) (binding ...) fallback (op arg ...))
           (and (identifier? #'op)
                (not (exists (lambda (id) (bound-identifier=? #'op id))
                             (syntax->list #'(input ...)))))
           (let* ([tag (lookup #'op #'define-component)]
                  [group? (memq tag '(row column))]
                  [positional? (memq tag '(card text button icon-button field))]
                  [args (syntax->list #'(arg ...))]
                  [options (and group? (pair? args)
                             (syntax-case (car args) ()
                               [(id . props) (eq? (syntax->datum #'id) 'options) #'props]
                               [_ #f]))]
                  [props (cond [group? (if options (syntax->list options) '())]
                               [positional? (and (pair? args) (cdr args))]
                               [else args])])
             (define (key? p)
               (syntax-case p ()
                 [(id _) (eq? (syntax->datum #'id) 'key)]
                 [_ #f]))
             (if (or (not (symbol? tag)) (eq? tag 'component) (not props) (exists key? props))
                 #'(define-component (name param ...) fallback)
                 (let* ([label (string-append "view/" (symbol->string (syntax->datum #'name)))]
                        [root (datum->syntax #'name (gensym label (string-append "moi.ui.root/v1/" label)))]
                        [slot (car (generate-temporaries '(slot)))]
                        [expr (if group?
                                  #`(op (options (key #,slot) #,@props) #,@(if options (cdr args) args))
                                  #`(op arg ... (key #,slot)))])
                   (with-syntax ([worker (datum->syntax #'static-view (syntax->datum #'name))]
                                 [kind (datum->syntax #'name (string->symbol label))]
                                 [key slot] [default root]
                                 [body expr])
                     #'(begin
                         (define-component (worker key param ...)
                           (bind-patterns (binding ...) body))
                         (define-component (name param ...) (worker 'default input ...))
                         (define-property name define-component (cons 'kind #'worker)))))))]
          [(_ name params inputs bindings fallback . rest)
           #'(define-component (name . params) fallback)]))))

  ;; Keep the original argument as a memo input, then destructure it
  ;; inside the builder. Optional parameters retain component semantics.
  (define-syntax component-form
    (lambda (form)
      (syntax-case form ()
        [(_ cached? name (arg ...) body more ...)
         (identifier? #'name)
         (let ([patterns '()] [inputs '()])
           (define (parameter a)
             (syntax-case a ()
               [(tag type field ...) (eq? (syntax->datum #'tag) 'fields)
                (let ([tmp (car (generate-temporaries '(record)))])
                  (set! patterns (cons (list a tmp) patterns))
                  (set! inputs (cons tmp inputs))
                  tmp)]
               [id (identifier? #'id)
                (begin (set! inputs (cons #'id inputs)) a)]
               [(id default) (identifier? #'id)
                (begin (set! inputs (cons #'id inputs)) a)]
               [_ (syntax-violation 'defview "expected a parameter, record pattern or [parameter default]" form a)]))
           (let ([params (let loop ([xs (syntax->list #'(arg ...))])
                           (if (null? xs) '()
                               (let ([param (parameter (car xs))]) (cons param (loop (cdr xs))))))])
             (with-syntax ([(param ...) params] [(input ...) (reverse inputs)]
                           [(binding ...) (reverse patterns)])
               (with-syntax ([render (if (null? patterns) #'(let () body more ...)
                                         #'(bind-patterns (binding ...) body more ...))])
                 (if (syntax->datum #'cached?)
                     #'(begin
                         (define identity (gensym))
                         (define-component (name param ...)
                           (memo 'name (list identity input ...) (lambda () render))))
                     #'(static-view name (param ...) (input ...) (binding ...) render body more ...))))))]
        [_ (syntax-violation 'defview "expected a name, parameters and a view body" form)])))
  (define-syntax defview
    (syntax-rules ()
      [(_ name args body ...) (component-form #f name args body ...)]))
  (define-syntax defmemo
    (lambda (form)
      (syntax-case form ()
        [(_ name text args body more ...)
         (and (identifier? #'name) (string? (syntax->datum #'text)))
         #'(begin (defmemo name args body more ...) (define-property name doc text))]
        [(_ name args body ...) #'(component-form #t name args body ...)])))
  (define-syntax match
    (syntax-rules ()
      [(_ expr clause ...) (match-value expr clause ...)]))
  (define-syntax defevent
    (syntax-rules ()
      [(_ name (state message) clause ...)
       (define (name state message) (match-message message clause ...))]))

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
          (let ([table (and (identifier? type) (lookup type #'record-shape))])
            (unless table (syntax-violation 'bind "expected a defstruct type" form type))
            (for-each
              (lambda (spec)
                (define (field id pat)
                  (let ([entry (assq (syntax->datum id) (cdr table))])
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
