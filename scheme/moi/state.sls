(library (moi state)
  (export define-model event-case event-fn effects with-effects extend-effects dispatch after every cancel)
  (import (chezscheme) (moi model) (only (moi private timers) after every cancel))

  ;; This library has no SDL dependency. Tests can call update directly.
  (define (event-fn tag . prefix)
    (unless (symbol? tag) (assertion-violation 'event-fn "expected a symbol" tag))
    (if (null? prefix)
        (lambda (value) (list tag value))
        (lambda (value) (cons tag (append prefix (list value))))))
  (define (with-effects model . effects) (values model effects))
  ;; Check the whole payload before running any clause body. Only traverse
  ;; as many pairs as the pattern names, even for malformed messages.
  (define-syntax bind-event
    (syntax-rules ()
      [(_ rest () miss body ...)
       (if (null? rest) (let () body ...) (miss))]
      [(_ rest (arg more ...) miss body ...)
       (if (pair? rest)
           (let ([arg (car rest)] [tail (cdr rest)])
             (bind-event tail (more ...) miss body ...))
           (miss))]))

  (define-syntax event-case
    (lambda (form)
      (define (check! ids)
        (let loop ([ids (syntax->list ids)] [seen '()])
          (unless (null? ids)
            (let ([id (car ids)])
              (unless (identifier? id)
                (syntax-violation 'event-case "expected an identifier" form id))
              (when (memq (syntax->datum id) seen)
                (syntax-violation 'event-case "duplicate tag or binding" form id))
              (loop (cdr ids) (cons (syntax->datum id) seen))))))
      (syntax-case form (else)
        [(_ expr [(tag arg ...) first body ...] ... [else default other ...])
         (begin
           (check! #'(tag ...))
           (for-each check! (syntax->list #'((arg ...) ...)))
           #'(let ([message expr])
               (define (miss) default other ...)
               (if (pair? message)
                   (let ([payload (cdr message)])
                     (case (car message)
                       [(tag) (bind-event payload (arg ...) miss first body ...)] ...
                       [else (miss)]))
                   (miss))))]
        [_ (syntax-violation 'event-case "expected [(tag argument ...) body ...] clauses and a final [else ...]" form)])))

  ;; Bind before recursing so guards and enabled constructors run in
  ;; source order, independent of Scheme's argument evaluation order.
  (define-syntax collect-effects
    (syntax-rules ()
      [(_) '()]
      [(_ [guard effect] more ...)
       (let* ([take? guard] [value (and take? effect)]
              [tail (collect-effects more ...)])
         (if take? (cons value tail) tail))]))
  (define-syntax effects
    (syntax-rules ()
      [(_ model [guard effect] ...)
       (let ([next model]) (values next (collect-effects [guard effect] ...)))]))

  ;; Match both update protocols without making a reducer know whether its
  ;; caller also schedules work. Execute the combined list after one commit.
  (define (receive-update produce receive)
    (call-with-values produce
      (case-lambda
        [(model) (receive model '())]
        [(model commands) (receive model commands)])))

  (define-syntax extend-effects
    (lambda (form)
      (syntax-case form ()
        [(_ [next update] body more ...)
         (identifier? #'next)
         #'(receive-update (lambda () update)
             (lambda (next prior)
               (receive-update (lambda () body more ...)
                 (lambda (result extra)
                   (values result (if (null? extra) prior (append prior extra)))))))]
        [_ (syntax-violation 'extend-effects "expected [name update] followed by an update body" form)])))

  (define (dispatch message) (lambda (send!) (send! message))))
