(library (moi ui)
  (export card row column each component text spacer checkbox button icon-button field)
  (import (chezscheme) (moi private instrument) (prefix (moi view tree) u:))

  ;; Keep property names contextual. Only the values enter the user's
  ;; expression environment. No dictionary or property parser at run time.
  (meta define (properties who form allowed items)
    (let loop ([items items] [seen '()])
      (if (null? items) seen
          (syntax-case (car items) ()
            [(name value)
             (identifier? #'name)
             (let ([key (syntax->datum #'name)])
               (unless (memq key allowed)
                 (syntax-violation who "unsupported property" form #'name))
               (when (assq key seen)
                 (syntax-violation who "duplicate property" form #'name))
               (loop (cdr items) (cons (cons key #'value) seen)))]
            [_ (syntax-violation who "expected (property value)" form (car items))]))))
  (meta define (args who form)
    (syntax-case form ()
      [(_ arg ...) (syntax->list #'(arg ...))]
      [_ (syntax-violation who "expected a view expression" form)]))
  (meta define (options? stx)
    (syntax-case stx ()
      [(tag . _) (eq? 'options (syntax->datum #'tag))]
      [_ #f]))
  (meta define (split who form items)
    (case who
      [(card text button icon-button field component)
       (when (null? items) (syntax-violation who "missing view argument" form))
       (values (list (car items)) (cdr items))]
      [(row column)
       (if (and (pair? items) (options? (car items)))
           (values (cdr items) (args who (car items)))
           (values items '()))]
      [else (values '() items)]))

  ;; Compare bindings, not spellings. Prefixes and renamed imports work,
  ;; and an unrelated procedure called text remains an ordinary child.
  (meta define (kind child)
    (syntax-case child ()
      [(op . _)
       (identifier? #'op)
       (let ([match (find (lambda (id) (free-identifier=? #'op id))
                          (list #'card #'row #'column #'text #'button #'icon-button
                                #'field #'checkbox #'spacer #'each))])
         (and match (syntax->datum match)))]
      [_ #f]))
  (meta define (children who form constructor key gap align parts)
    (let ([used '()] [dynamic? #f])
      (define (check child)
        (let ([tag (kind child)])
          (cond
            [(eq? tag 'each) (set! dynamic? #t)]
            [tag
             (let-values ([(pos props) (split tag child (args tag child))])
               (unless (exists (lambda (p)
                                 (syntax-case p ()
                                   [(name _) (eq? 'key (syntax->datum #'name))]
                                   [_ #f])) props)
                 (when (memq tag used)
                   (syntax-violation who "ambiguous sibling identity, supply (key id)" form child))
                 (set! used (cons tag used))))])))
      (for-each check parts)
      (if dynamic?
          (let ([lists (map (lambda (child)
                              (if (eq? 'each (kind child)) child #`(list #,child)))
                            parts)])
            #`(apply #,constructor #,key #,gap #,align (append #,@lists)))
          #`(#,constructor #,key #,gap #,align #,@parts))))

  (define-syntax each
    (lambda (form)
      (syntax-case form ()
        [(_ [item source] (prop id) child)
         (and (identifier? #'item) (eq? 'key (syntax->datum #'prop)))
         #'(map (lambda (item) (u:keyed id child)) source)]
        [_ (syntax-violation 'each "expected [item list] (key id) child" form)])))

  (define (curve v) (if (eq? 'spring v) 'bounce v))
  (meta define (motion-value v)
    (syntax-case v (quote)
      [(quote token) (eq? 'spring (syntax->datum #'token)) #''bounce]
      [_ #`(curve #,v)]))
  (meta define (build who form)
    (define allowed
      (case who
        [(card) '(padding corner-radius finish)]
        [(row column) '(gap align)]
        [(text) '(font-size font-weight color)]
        [(checkbox) '(name checked on-change disabled corner-radius)]
        [(button) '(on-click selected disabled corner-radius)]
        [(icon-button) '(name on-click selected disabled corner-radius)]
        [(field) '(value on-change leading trailing disabled corner-radius)]
        [(component) '(disabled selected corner-radius)]
        [else '()]))
    (let-values ([(pos named) (split who form (args who form))])
      (define props (properties who form (append '(key animate) allowed) named))
      (define (get k . default)
        (cond [(assq k props) => cdr]
              [(pair? default) (car default)]
              [else (syntax-violation who (format "missing required property ~a" k) form)]))
      (define key (get 'key #`(quote #,(datum->syntax #'build who))))
      (define base
        (case who
          [(card) #`(u:surface #,key #,(get 'finish #''solid) #,(get 'padding #''lg) #,(car pos))]
          [(row column)
           (children who form (if (eq? who 'row) #'u:row #'u:column)
                     key (get 'gap #''sm) (get 'align #''center) pos)]
          [(checkbox)
           #`(u:checkmark #,key #,(get 'name #'"Complete task") #,(get 'checked) #,(get 'on-change))]
          [(text)
           (let ([label #`(u:label #,key #,(car pos))])
             (if (exists (lambda (k) (assq k props)) '(font-size font-weight color))
                 #`(u:typography #,(get 'font-size #'#f) #,(get 'font-weight #'#f)
                                 #,(get 'color #'#f) #,label)
                 label))]
          [(spacer) #`(u:spacer #,key)]
          [(icon-button) #`(u:icon-button #,key #,(car pos) #,(get 'name #'#f) #,(get 'on-click))]
          [(button) #`(u:button #,key #,(car pos) #,(get 'on-click))]
          [(field)
           (let ([input #`(u:field #,key #,(car pos) #,(get 'value) #,(get 'on-change))])
             (if (or (assq 'leading props) (assq 'trailing props))
                 #`(u:field-content #,(get 'leading #'#f) #,(get 'trailing #'#f) #,input)
                 input))]
          [(component) (if (assq 'key props) #`(u:keyed #,key #,(car pos)) (car pos))]))
      (define (wrap tag op child)
        (if (assq tag props) #`(#,op #,(get tag) #,child) child))
      (let ([el (wrap 'disabled #'u:disabled
                  (wrap 'selected #'u:selected
                    (wrap 'corner-radius #'u:corner-radius base)))])
        (mark-control form
          (if (assq 'animate props)
              #`(u:transition #,(motion-value (get 'animate)) #,el)
              el)))))

  (define-syntax card (lambda (form) (build 'card form)))
  (define-syntax row (lambda (form) (build 'row form)))
  (define-syntax column (lambda (form) (build 'column form)))
  (define-syntax text (lambda (form) (build 'text form)))
  (define-syntax checkbox (lambda (form) (build 'checkbox form)))
  (define-syntax icon-button (lambda (form) (build 'icon-button form)))
  (define-syntax field (lambda (form) (build 'field form)))
  (define-syntax button (lambda (form) (build 'button form)))
  (define-syntax spacer (lambda (form) (build 'spacer form)))
  (define-syntax component (lambda (form) (build 'component form))))
