(library (moi model)
  (export define-model)
  (import (chezscheme))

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
                   (syntax-violation (syntax->datum #'who) "unknown model field" form key))
                 (when (hashtable-contains? table name)
                   (syntax-violation (syntax->datum #'who) "duplicate model field" form key))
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

  (define-syntax define-model
    (lambda (form)
      (syntax-case form ()
        [(_ name [field default] ...)
         (and (identifier? #'name) (for-all identifier? (syntax->list #'(field ...))))
         (let* ([base (symbol->string (syntax->datum #'name))]
                [names (syntax->list #'(field ...))])
           (define (id . parts)
             (datum->syntax #'name (string->symbol (apply string-append parts))))
           (let loop ([xs names] [seen '(update)])
             (unless (null? xs)
               (let ([key (syntax->datum (car xs))])
                 (when (memq key seen)
                   (syntax-violation 'define-model "duplicate or reserved field" form (car xs)))
                 (loop (cdr xs) (cons key seen)))))
           (with-syntax ([make (id "make-" base)] [pred (id base "?")]
                         [update (id base "-update")]
                         [(getter ...) (map (lambda (f) (id base "-" (symbol->string (syntax->datum f)))) names)]
                         [(init ...) (generate-temporaries names)])
             #'(begin
                 (define-record-type (name raw pred)
                   (fields (immutable field getter) ...))
                 (define (make)
                   (let* ([init default] ...) (raw init ...)))
                 (define-syntax update
                   (syntax-rules ()
                     [(_ source) source]
                     [(_ source change (... ...))
                      (copy-model update raw pred ([field getter] ...)
                                  source change (... ...))])))))]
        [_ (syntax-violation 'define-model "expected a name and [field default] pairs" form)]))))
