(library (moi private patterns)
  (export match-value match-message)
  (import (chezscheme) (only (moi private records) record-shape))

  ;; Keep the normal event path a single tag dispatch. Within each tag
  ;; payloads are tested in source order. The fallback stays outside every
  ;; payload binding, including when a guard rejects a successful match.
  (define-syntax match-message
    (lambda (form)
      (define groups '())
      (define (collect clause)
        (syntax-case clause ()
          [(on (tag item ...) body more ...)
           (and (eq? (syntax->datum #'on) 'on) (identifier? #'tag))
           (let* ([name (syntax->datum #'tag)] [group (assq name groups)]
                  [entry #'[(list item ...) body more ...]])
             (if group (set-cdr! group (cons entry (cdr group)))
                 (set! groups (cons (list name entry) groups))))]
          [_ (syntax-violation 'defevent "expected (on (tag pattern ...) => body ...) or (on (tag pattern ...) when test => body ...)" form clause)]))
      (syntax-case form ()
        [(_ expr clause ... (fallback-name arrow first other ...))
         (and (eq? (syntax->datum #'fallback-name) 'else) (eq? (syntax->datum #'arrow) '=>))
         (begin
           (for-each collect (syntax->list #'(clause ...)))
           (with-syntax ([((tag arm ...) ...)
                          (map (lambda (g) (cons (datum->syntax #'match-message (car g))
                                                 (reverse (cdr g)))) groups)])
             #'(let ([message expr])
                 (define (fallback) first other ...)
                 (if (pair? message)
                     (case (car message)
                       [(tag) (match-value (cdr message) arm ... [else => (fallback)])] ...
                       [else (fallback)])
                     (fallback)))))]
        [_ (syntax-violation 'defevent "expected a final (else => body ...)" form)])))

  (define-syntax match-value
    (lambda (form)
      (lambda (lookup)
        (define previous '())
        (define (bad pat msg) (syntax-violation 'match msg form pat))
        ;; Each shape conservatively describes what an unguarded clause
        ;; accepts. A variable and a discard are both unrestricted.
        (define (covers? a b)
          (or (eq? a 'any) (equal? a b)
              (and (pair? a) (pair? b) (memq (car a) '(list vector))
                   (eq? (car a) (car b)) (= (length a) (length b))
                   (for-all covers? (cdr a) (cdr b)))))
        (define (compile clause input)
          (define steps '())
          (define bindings '())
          (define (save expr)
            (let ([tmp (car (generate-temporaries '(value)))])
              (set! steps (cons (cons tmp expr) steps))
              tmp))
          (define (require! test)
            (set! steps (cons (cons #f test) steps)))
          (define (sequence kind items src)
            (define vector-kind? (eq? kind 'vector))
            (when vector-kind? (require! #`(vector? #,src)))
            (let loop ([xs items] [tail src] [i 0] [shapes '()])
              (cond
                [(null? xs)
                 (require! (if vector-kind? #`(= (vector-length #,src) #,i) #`(null? #,tail)))
                 (cons kind (reverse shapes))]
                [(eq? '& (syntax->datum (car xs)))
                 (unless (= (length xs) 2) (bad (car xs) "expected one rest pattern after &"))
                 (unless vector-kind? (require! #`(list? #,tail)))
                 (list 'rest kind (reverse shapes)
                       (walk (cadr xs) (if vector-kind?
                                           (save #`(vector-copy #,src #,i (- (vector-length #,src) #,i)))
                                           tail)))]
                [else
                 (require! (if vector-kind? #`(< #,i (vector-length #,src)) #`(pair? #,tail)))
                 (let* ([item (save (if vector-kind? #`(vector-ref #,src #,i) #`(car #,tail)))]
                        [shape (walk (car xs) item)]
                        [next (if vector-kind? src (save #`(cdr #,tail)))])
                   (loop (cdr xs) next (+ i 1) (cons shape shapes)))])))
          (define (fields type specs src)
            (define info (and (identifier? type) (lookup type #'record-shape)))
            (define names '())
            (define (field key target)
              (let* ([k (syntax->datum key)] [get (assq k (cdr info))])
                (unless get (bad key "unknown field"))
                (when (memq k names) (bad key "duplicate field"))
                (set! names (cons k names))
                (cons k (walk target (save #`(#,(cdr get) #,src))))))
            (unless info (bad type "expected a defstruct type"))
            (require! #`(#,(car info) #,src))
            (cons 'fields
              (cons (syntax->datum type)
                (map (lambda (spec)
                       (syntax-case spec ()
                         [key (identifier? #'key) (field #'key #'key)]
                         [(key marker target)
                          (and (identifier? #'key) (eq? 'as (syntax->datum #'marker)))
                          (field #'key #'target)]
                         [_ (bad spec "expected a field or [field as pattern]")]))
                     specs))))
          (define (literal pat src)
            (require! #`(equal? #,src '#,pat))
            (list 'literal (syntax->datum pat)))
          (define (walk pat src)
            (syntax-case pat (quote)
              [(quote datum) (literal #'datum src)]
              [id (identifier? #'id)
               (begin
                 (unless (eq? '_ (syntax->datum pat))
                   (when (memq (syntax->datum pat) '(& else)) (bad pat "unexpected pattern name"))
                   (when (exists (lambda (b) (bound-identifier=? (car b) pat)) bindings)
                     (bad pat "duplicate binding"))
                   (set! bindings (cons (list pat src) bindings)))
                 'any)]
              ;; (:ok value) is the tagged-list shorthand for (list :ok value).
              [((quote tag) item ...) (identifier? #'tag)
               (sequence 'list (syntax->list pat) src)]
              [(kind item ...) (memq (syntax->datum #'kind) '(list vector))
               (sequence (syntax->datum #'kind) (syntax->list #'(item ...)) src)]
              [(tag type spec ...) (eq? 'fields (syntax->datum #'tag))
               (fields #'type (syntax->list #'(spec ...)) src)]
              [datum (let ([x (syntax->datum pat)])
                       (or (number? x) (boolean? x) (string? x) (char? x) (null? x)))
               (literal pat src)]
              [_ (bad pat "expected a name, literal, list, vector or record pattern")]))
          (define (result pattern guard body)
            (let ([shape (walk pattern input)])
              (when (exists (lambda (p) (covers? p shape)) previous)
                (bad pattern "unreachable pattern after an earlier unguarded clause"))
              (unless guard (set! previous (cons shape previous)))
              (with-syntax ([(binding ...) bindings]
                            [answer (if guard #`(if #,guard #,body (miss)) body)])
                (fold-left
                  (lambda (yes step)
                    (if (car step)
                        #`(let ([#,(car step) #,(cdr step)]) #,yes)
                        #`(if #,(cdr step) #,yes (miss))))
                  #'(let (binding ...) answer) steps))))
          ;; These markers are contextual. A binding called when or on
          ;; elsewhere in the program has no effect on a clause.
          (syntax-case clause ()
            [(pat marker test arrow first more ...)
             (and (eq? (syntax->datum #'marker) 'when) (eq? (syntax->datum #'arrow) '=>))
             (result #'pat #'test #'(let () first more ...))]
            [(pat arrow first more ...)
             (eq? (syntax->datum #'arrow) '=>)
             (result #'pat #f #'(let () first more ...))]
            [(_ marker more ...)
             (memq (syntax->datum #'marker) '(when =>))
             (bad #'marker "expected when test => body or => body")]
            [_ (bad clause "expected pattern => body or pattern when test => body")]))
        (define (chain clauses)
          (syntax-case clauses ()
            [([fallback arrow first other ...])
             (and (eq? (syntax->datum #'fallback) 'else) (eq? (syntax->datum #'arrow) '=>))
             #'(let () first other ...)]
            [([fallback . tail] more ...)
             (eq? (syntax->datum #'fallback) 'else)
             (bad #'fallback "expected a final [else => body ...]")]
            [(clause more ...)
             (let* ([body (compile #'clause #'value)] [rest (chain #'(more ...))])
               #`(let ([miss (lambda () #,rest)]) #,body))]
            [_ (bad form "expected a final [else => body ...]")]))
        (syntax-case form ()
          [(_ expr clause ...)
           #`(let ([value expr]) #,(chain #'(clause ...)))])))))
