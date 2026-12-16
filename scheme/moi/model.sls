(library (moi model)
  (export define-model)
  (import (chezscheme) (only (moi private records) copy-model))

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
