(library (moi private braces)
  (export group-patterns)
  (import (chezscheme))

  ;; Chez reads braces as individual symbols. Group only those tokens,
  ;; preserving the actual source spans of the type and every binding.
  ;; The console passes plain datums and the compiler and editor pass annotations.
  (define (group-patterns form)
    (define (raw a) (if (annotation? a) (annotation-stripped a) a))
    (define (expr a) (if (annotation? a) (annotation-expression a) a))
    (define (brace? x name)
      (and (eq? (raw x) name)
           (or (not (annotation? x))
               (let ([s (annotation-source x)])
                 (= 1 (- (source-object-efp s) (source-object-bfp s)))))))
    (define left (string->symbol "{"))
    (define right (string->symbol "}"))
    (define (wrap x first last)
      (if (annotation? first)
          (let* ([s (annotation-source first)]
                 [span (if (eq? first last) s
                           (make-source-object (source-object-sfd s) (source-object-bfp s)
                             (source-object-efp (annotation-source last))))])
            (make-annotation x span (if (pair? x) (map raw x) x)))
          x))
    (define (bad x why)
      (syntax-violation 'moi why (datum->syntax #'group-patterns x)))
    (define (group xs depth opening)
      (let loop ([xs xs] [acc '()])
        (cond
          [(null? xs)
           (when opening (bad opening "missing } in record pattern"))
           (values (reverse acc) '())]
          [(and (zero? depth) (brace? (car xs) right))
           (unless opening (bad (car xs) "unexpected } in record pattern"))
           (unless (and (pair? acc) (symbol? (raw (car (last-pair acc)))))
             (bad opening "expected a record type after {"))
           (values (wrap (cons (wrap 'fields opening opening) (reverse acc)) opening (car xs)) (cdr xs))]
          [(and (zero? depth) (brace? (car xs) left))
           (let-values ([(pattern tail) (group (cdr xs) depth (car xs))])
             (loop tail (cons pattern acc)))]
          [else (loop (cdr xs) (cons (walk (car xs) depth) acc))])))
    (define (walk a depth)
      (let ([xs (expr a)])
        (cond
          [(not (and (pair? xs) (list? xs))) a]
          [(and (zero? depth) (memq (raw (car xs)) '(quote syntax))) a]
          [else
           (let* ([d (case (raw (car xs))
                       [(quasiquote quasisyntax) (+ depth 1)]
                       [(unquote unquote-splicing unsyntax unsyntax-splicing) (max 0 (- depth 1))]
                       [else depth])])
             (let-values ([(items tail) (group xs d #f)])
               (if (and (= (length xs) (length items)) (for-all eq? xs items)) a (wrap items a a))))])))
    (when (or (brace? form left) (brace? form right))
      (bad form "record patterns belong inside a form"))
    (walk form 0)))
