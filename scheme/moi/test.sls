(library (moi test)
  (export test test-each expect expect-near expect-raises
          with-fixture)
  (import (chezscheme) (moi private test-runner))

  ;; Capture the keyword's original location. The .moi frontend may have
  ;; rewritten a field access or a keyword inside the expression already.
  (define-syntax location
    (lambda (form)
      (syntax-case form ()
        [(_ keyword)
         (let ([a (syntax->annotation #'keyword)])
           (datum->syntax #'keyword
             (and (annotation? a)
                  (call-with-values
                    (lambda () (locate-source-object-source (annotation-source a) #t #t))
                    (case-lambda
                      [(file line column) (list 'quote (list file line column))]
                      [() #f])))))])))

  ;; A file can bind an intermediate result after an action. Start a fresh
  ;; lexical body at that point, keeping adjacent local definitions together.
  (define-syntax test-body
    (lambda (form)
      (define (declaration? x)
        (syntax-case x ()
          [(head . tail)
           (memq (syntax->datum #'head) '(def defn defevent defview defstruct defsignal defcomputed defmemo
                                     define define-values define-syntax define-record-type))]
          [_ #f]))
      (define (body forms started?)
        (cond
          [(null? forms) '()]
          [(and started? (declaration? (car forms)))
           (with-syntax ([(next ...) (body forms #f)]) (list #'(let () next ...)))]
          [else (cons (car forms) (body (cdr forms) (not (declaration? (car forms)))))]))
      (syntax-case form ()
        [(_ first rest ...)
         (with-syntax ([(step ...) (body (syntax->list #'(first rest ...)) #f)])
           #'(let () step ...))])))

  (define-syntax test
    (syntax-rules ()
      [(_ label first rest ...)
       (run-case label (lambda () (test-body first rest ...)))]))

  (define-syntax test-each
    (lambda (form)
      (syntax-case form ()
        [(k label (id ids ...) ((value ...) more ...) first rest ...)
         (let ([names (syntax->list #'(id ids ...))]
               [rows (syntax->list #'((value ...) more ...))])
           (unless (for-all identifier? names)
             (syntax-violation 'test-each "expected row parameter names" form))
           (for-each
             (lambda (row)
               (syntax-case row ()
                 [(item ...)
                  (unless (= (length names) (length (syntax->list #'(item ...))))
                    (syntax-violation 'test-each "wrong number of values in row" form row))]
                 [_ (syntax-violation 'test-each "expected a row of values" form row)]))
             rows)
           (with-syntax ([((arg ...) ...) rows]
                         [(index ...) (datum->syntax #'k (map add1 (iota (length rows))))])
             #'(let ([name (checked-test-name label)] [body (lambda (id ids ...) (test-body first rest ...))])
                 (run-case (format "~a [~a]" name index) (lambda () (body arg ...))) ...)))]
        [_ (syntax-violation 'test-each "expected name, parameters, one or more rows and a body" form)])))

  (define-syntax with-fixture
    (syntax-rules ()
      [(_ (id acquire release) first rest ...)
       (let ([id acquire])
         (dynamic-wind void (lambda () (test-body first rest ...)) (lambda () release)))]))

  (define-syntax expect
    (lambda (form)
      (syntax-case form (=>)
        [(k expr => result)
         #'(let* ([actual expr] [wanted result])
             (unless (equal? actual wanted)
               (mismatch (location k) 'expr wanted actual)))]
        [(k predicate)
         #'(unless predicate (mismatch (location k) 'predicate 'truthy #f))]
        [_ (syntax-violation 'expect "use (expect predicate) or (expect actual => expected)" form)])))

  (define-syntax expect-near
    (lambda (form)
      (syntax-case form (=>)
        [(k expr => result tolerance)
         #'(let* ([actual expr] [wanted result] [epsilon tolerance])
             (unless (and (real? epsilon) (finite? epsilon) (>= epsilon 0))
               (error 'expect-near "expected a finite nonnegative tolerance" epsilon))
             (unless (<= (abs (- actual wanted)) epsilon)
               (mismatch (location k) 'expr (list wanted 'within epsilon) actual)))]
        [_ (syntax-violation 'expect-near "use (expect-near actual => expected tolerance)" form)])))

  (define-syntax expect-raises
    (lambda (form)
      (syntax-case form ()
        [(k predicate expr)
         #'(let ([matches? predicate])
             (unless (guard (e [(matches? e) #t] [else (raise e)]) expr #f)
               (mismatch (location k) 'expr 'predicate 'no-exception)))]
        [_ (syntax-violation 'expect-raises "use (expect-raises predicate expression)" form)]))))
