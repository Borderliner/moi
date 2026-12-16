(library (moi private records)
  (export define-struct record-shape copy-model)
  (import (chezscheme))

  ;; A lexical property on each constructor, also available through imports.
  (define record-shape #f)

  ;; Keep the record constructor and accessors bound to their defining
  ;; library, even when the caller imports just the updater under a prefix.
  (define-syntax copy-model
    (lambda (form)
      (syntax-case form ()
        [(_ who raw pred ([field read-field] ...) source [key value] ...)
         (let* ([keys (syntax->list #'(key ...))]
                [temps (generate-temporaries keys)]
                [names (syntax->datum #'(field ...))]
                [table (make-eq-hashtable)])
           (for-each
             (lambda (key temp)
               (let ([name (syntax->datum key)])
                 (unless (and (identifier? key) (memq name names))
                   (syntax-violation (syntax->datum #'who) "unknown record field" form key))
                 (when (hashtable-contains? table name)
                   (syntax-violation (syntax->datum #'who) "duplicate record field" form key))
                 (hashtable-set! table name temp)))
             keys temps)
           (with-syntax ([(temp ...) temps]
                         [(result ...)
                          (map (lambda (name accessor)
                                 (or (hashtable-ref table name #f)
                                     #`(#,accessor original)))
                               names (syntax->list #'(read-field ...)))])
             #'(let ([original source])
                 (unless (pred original)
                   (assertion-violation 'who "wrong model type" original))
                 (let* ([temp value] ...)
                   (raw result ...)))))])))


  ;; Evaluate supplied expressions in source order. Only then call the
  ;; omitted fields' initializers, in declaration order, at the defining site.
  (define-syntax initialize
    (lambda (form)
      (syntax-case form ()
        [(_ who ctor ([field init ...] ...) [key expr] ...)
         (let* ([keys (syntax->list #'(key ...))]
                [temps (generate-temporaries keys)]
                [names (syntax->datum #'(field ...))]
                [table (make-eq-hashtable)])
           (define (problem key message)
             (syntax-violation (syntax->datum #'who) message form key))
           (for-each
             (lambda (key tmp)
               (let ([k (syntax->datum key)])
                 (unless (and (identifier? key) (memq k names))
                   (problem key "unknown record field"))
                 (when (hashtable-contains? table k)
                   (problem key "duplicate record field"))
                 (hashtable-set! table k tmp)))
             keys temps)
           (with-syntax ([(tmp ...) temps]
                         [(arg ...) (generate-temporaries names)]
                         [(value ...)
                          (map (lambda (name defaults)
                                 (or (hashtable-ref table name #f)
                                     (syntax-case defaults ()
                                       [(thunk) #'(thunk)]
                                       [() (problem #'who (format "missing required field ~s" name))])))
                               names (syntax->list #'((init ...) ...)))])
             #'(let* ([tmp expr] ... [arg value] ...) (ctor arg ...))))]
        [(_ who . rest)
         (syntax-violation (syntax->datum #'who) "expected [field value] pairs" form)])))

  (define-syntax define-struct
    (lambda (form)
      (syntax-case form ()
        [(_ name spec ...)
         (identifier? #'name)
         (let* ([base (symbol->string (syntax->datum #'name))]
                [specs (syntax->list #'(spec ...))]
                [seen '(new update)]
                [defaults '()])
           (define (id suffix)
             (datum->syntax #'name (string->symbol (string-append base suffix))))
           (define (check! key)
             (let ([k (syntax->datum key)])
               (when (memq k seen)
                 (syntax-violation 'defstruct "duplicate or reserved field (new and update are reserved)" form key))
               (set! seen (cons k seen))))
           (define (parse s)
             (syntax-case s ()
               [key (identifier? #'key) (begin (check! #'key) #'(key))]
               [(key expr) (identifier? #'key)
                (begin
                  (check! #'key)
                  (with-syntax ([(init) (generate-temporaries '(init))])
                    (set! defaults (cons #'(define (init) expr) defaults))
                    #'(key init)))]
               [_ (syntax-violation 'defstruct "expected a field name or [field default]" form s)]))
           (with-syntax ([type (datum->syntax #'define-struct (syntax->datum #'name))]
                         [pred (id "?")] [new (id "-new")] [update (id "-update")]
                         [((key init ...) ...) (map parse specs)])
             (with-syntax ([(getter ...) (map (lambda (key) (id (string-append "-" (symbol->string key))))
                                              (syntax->datum #'(key ...)))]
                           [(default ...) (reverse defaults)])
               #'(begin
                   (define-record-type (type name pred)
                     (fields (immutable key getter) ...))
                   default ...
                   (define-property name record-shape
                     (cons #'pred (list (cons 'key #'getter) ...)))
                   (define-syntax new
                     (syntax-rules ()
                       [(_ pair (... ...))
                        (initialize new name ([key init ...] ...) pair (... ...))]))
                   (define-syntax update
                     (syntax-rules ()
                       [(_ src) src]
                       [(_ src pair (... ...))
                        (copy-model update name pred ([key getter] ...) src pair (... ...))]))))))]
        [_ (syntax-violation 'defstruct "expected a name followed by fields" form)]))))
