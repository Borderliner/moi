(library (moi private language)
  (export moi-source moi-form)
  (import (chezscheme) (moi private braces) (moi fields) (only (moi private instrument) preserve-form) (only (moi state) define-model event-case)
          (only (moi view tree) define-component) (only (moi reactive) get))

  ;; Retain the reader's original annotations, including those on nested
  ;; identifiers. The staging file supplies bindings, never source text.
  (define-syntax moi-source
    (lambda (form)
      (define (read-body path context)
        (let* ([b (open-file-input-port path)]
               [sfd (make-source-file-descriptor path b #t)]
               [p (transcoded-port b (current-transcoder))])
          (dynamic-wind
            void
            (lambda ()
              (let loop ([fp 0] [forms '()])
                (let-values ([(x next) (get-datum/annotations p sfd fp)])
                  (if (eof-object? x)
                      (let ([all (reverse forms)])
                        (syntax-case (car all) ()
                          [(tag name exports imports body ...)
                           (eq? 'library (syntax->datum #'tag))
                           (if (null? (cdr all))
                               (syntax->list #'(body ...))
                               (syntax-violation 'moi "one library per file" (cadr all)))]
                          [_ (cdr all)]))
                      (loop next (cons (datum->syntax context (group-patterns x)) forms))))))
            (lambda () (close-port p)))))
      (syntax-case form ()
        [(k path)
         (with-syntax ([(body ...) (read-body (syntax->datum #'path) #'k)])
           #'(begin (moi-form body) ...))])))

  ;; Check handwritten syntax before expansion. A macro in an imported
  ;; library remains free to implement a view with define or lambda.
  (define-syntax moi-form
    (lambda (form)
      (define forbidden
        (list (cons #'define "def or defn") (cons #'lambda "fn")
              (cons #'case-lambda "fn case or defn case")
              (cons #'define-record-type "defstruct") (cons #'define-model "defstruct")
              (cons #'define-component "defview") (cons #'event-case "defevent")
              (cons #'include "a library import") (cons #'import "the import header")
              (cons #'module "a separate library") (cons #'alias "rename in the import header")
              (cons #'define-syntax "a macro exported from a .sls library")))
      (define (location x)
        (let ([a (syntax->annotation x)])
          (if (annotation? a)
              (call-with-values
                (lambda () (locate-source-object-source (annotation-source a) #t #t))
                (case-lambda
                  [(file line col) (format "~a:~a:~a" file line col)]
                  [() "<repl>"]))
              "<repl>")))
      (define (fail x message)
        (syntax-violation 'moi (format "~a: ~a" (location x) message) x))
      (define (check! id)
        (let ([name (syntax->datum id)])
          (when (eq? name 'defmodel) (fail id "use defstruct in place of defmodel and Type-new in place of make-Type"))
          (for-each
            (lambda (entry)
              (when (or (eq? name (syntax->datum (car entry)))
                        (free-identifier=? id (car entry)))
                (fail id (format "use ~a in place of ~a" (cdr entry) name))))
            forbidden)))
      (define (identifier id)
        (define text (symbol->string (syntax->datum id)))
        (define n (string-length text))
        (define read? (and (> n 1) (char=? (string-ref text 0) #\@)))
        (define (part start end)
          (when (= start end) (fail id "expected a name on both sides of ."))
          (datum->syntax id (string->symbol (substring text start end))))
        (check! id)
        (if (and (> n 1) (char=? (string-ref text 0) #\:))
            #`(quote #,(part 1 n))
            (let loop ([i 0] [start (if read? 1 0)] [receiver #f])
              (cond
                [(and (< i n) (not (char=? (string-ref text i) #\.)))
                 (loop (+ i 1) start receiver)]
                [(and (= i n) (not receiver) (not read?)) id]
                [else
                 (let* ([name (part start i)]
                        [read (if receiver
                                  #`(field-ref #,receiver '#,name #,(location id))
                                  (begin (check! name)
                                         (if read? #`(get #,name) name)))])
                   (if (= i n) read (loop (+ i 1) (+ i 1) read)))]))))
      (define (walk x depth) (walk-form x depth #f))
      (define (walk-form x depth top?)
        (define (each xs d)
          (syntax-case xs ()
            [() #'()]
            [(a . b) #`(#,(walk #'a d) . #,(each #'b d))]
            [tail (walk #'tail d)]))
        (syntax-case x (quote quasiquote unquote unquote-splicing)
          [(quote datum) (= depth 0) x]
          [(quasiquote datum) #`(quasiquote #,(walk #'datum (+ depth 1)))]
          [(unquote expr ...) (> depth 0)
           #`(unquote . #,(each #'(expr ...) (- depth 1)))]
          [(unquote-splicing expr ...) (> depth 0)
           #`(unquote-splicing . #,(each #'(expr ...) (- depth 1)))]
          [#(item ...) (> depth 0)
           (with-syntax ([(item ...) (each #'(item ...) depth)]) #'#(item ...))]
          [(tag type spec ...)
           (and (= depth 0) (eq? 'fields (syntax->datum #'tag)))
           (begin
             (for-each
               (lambda (spec)
                 (syntax-case spec ()
                   [(key alias) (fail spec "write [field as name] in a fields pattern")]
                   [_ (void)]))
               (syntax->list #'(spec ...)))
             (each x depth))]
          [(a . b) (if top? (each x depth) (preserve-form x (each x depth)))]
          [id (and (= depth 0) (identifier? #'id)) (identifier #'id)]
          [_ x]))
      (syntax-case form ()
        [(_ input) (walk-form #'input 0 #t)]))))
