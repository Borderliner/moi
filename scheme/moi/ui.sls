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

  ;; Keep the common literals on the macro side. Slot counts are per
  ;; expansion, never process state. A standalone root has its own scope
  ;; so a forwarded root cannot take the first direct child's slot.
  (meta define (literal tag index)
    (let* ([text (symbol->string tag)]
           [name (if index (string-append text "#" (number->string index)) text)]
           [uid (string-append (if index "moi.ui.slot/v1/" "moi.ui.root/v1/") name)])
      (datum->syntax #'literal (list 'quote (gensym name uid)))))
  ;; Bounded expansion-only cache of quoted constants. A miss produces
  ;; the very same symbol, regardless of compilation order or process.
  (meta define defaults
    (map (lambda (tag) (cons tag (make-vector 256 #f)))
         '(card row column checkbox text spacer button icon-button field)))
  (meta define (automatic tag index)
    (let* ([entry (assq tag defaults)] [offset (if index (+ index 1) 0)])
      (if (and entry (< offset (vector-length (cdr entry))))
          (or (vector-ref (cdr entry) offset)
              (let ([expr (literal tag index)])
                (vector-set! (cdr entry) offset expr)
                expr))
          (literal tag index))))

  ;; Resolve the binding, so a renamed text is still a label and an
  ;; unrelated procedure named text is never rewritten. Slots are local
  ;; to one group and count only unkeyed occurrences of the same kind.
  (meta define (children constructor key gap align parts lookup build)
    (define counters (make-eq-hashtable 4))
    (define dynamic? #f)
    (define (allocate tag)
      (let ([index (hashtable-ref counters tag 0)])
        (hashtable-set! counters tag (+ index 1))
        (automatic tag index)))
    (define (child part)
      (syntax-case part (if)
        [(if test yes no)
         (let* ([a (child #'yes)] [b (child #'no)])
           #`(if test #,a #,b))]
        [(op . args)
         (identifier? #'op)
         (let ([tag (lookup #'op #'u:define-component)])
           (cond
             [(not tag) part]
             [(pair? tag)
              (preserve-form part #`(#,(cdr tag) #,(allocate (car tag)) . args))]
             [else (build tag part lookup allocate child)]))]
        [_ part]))
    ;; Use a specified order for counters. An each is a splice rather
    ;; than one static child and consumes no slot, even for an empty list.
    (define items
      (let loop ([xs parts] [out '()])
        (if (null? xs) (reverse out)
            (let* ([part (car xs)]
                   [splice? (syntax-case part (each) [(each . _) #t] [_ #f])])
              (when splice? (set! dynamic? #t))
              (loop (cdr xs) (cons (if splice? part (child part)) out))))))
    (if dynamic?
        (let ([lists (map (lambda (item)
                            (syntax-case item (each) [(each . _) item] [_ #`(list #,item)]))
                          items)])
          #`(apply #,constructor #,key #,gap #,align (append #,@lists)))
        #`(#,constructor #,key #,gap #,align #,@items)))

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
  (meta define (build who form lookup allocate child)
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
      (define key (if (or (eq? who 'component) (assq 'key props))
                      (get 'key #f) (allocate who)))
      (define base
        (case who
          [(card) #`(u:surface #,key #,(get 'finish #''solid) #,(get 'padding #''lg) #,(car pos))]
          [(row column)
           (children (if (eq? who 'row) #'u:row #'u:column)
                     key (get 'gap #''sm) (get 'align #''center) pos lookup build)]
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
          [(component) (if (assq 'key props) #`(u:keyed #,key #,(car pos)) (child (car pos)))]))
      (define (wrap tag op child)
        (if (assq tag props) #`(#,op #,(get tag) #,child) child))
      (let ([el (wrap 'disabled #'u:disabled
                  (wrap 'selected #'u:selected
                    (wrap 'corner-radius #'u:corner-radius base)))])
        (mark-control form
          (if (assq 'animate props)
              #`(u:transition #,(motion-value (get 'animate)) #,el)
              el)))))

  (meta define (transform tag)
    (lambda (form)
      (lambda (lookup)
        (build tag form lookup (lambda (kind) (automatic kind #f)) values))))
  (define-syntax card (transform 'card))
  (define-syntax row (transform 'row))
  (define-syntax column (transform 'column))
  (define-syntax text (transform 'text))
  (define-syntax checkbox (transform 'checkbox))
  (define-syntax icon-button (transform 'icon-button))
  (define-syntax field (transform 'field))
  (define-syntax button (transform 'button))
  (define-syntax spacer (transform 'spacer))
  (define-syntax component (transform 'component))

  ;; The same lexical property carries a built-in's kind or the
  ;; slot-aware entry point of a directly rooted defview.
  (define-syntax register
    (syntax-rules ()
      [(_ id ...) (begin (define-property id u:define-component 'id) ...)]))
  (register card row column text checkbox icon-button field button spacer component))
