(library (moi state)
  (export define-model event-case event-fn effects with-effects extend-effects dispatch after every cancel)
  (import (chezscheme) (moi model) (only (moi private patterns) match-message) (only (moi private timers) after every cancel))

  ;; This library has no SDL dependency. Tests can call update directly.
  (define (event-fn tag . prefix)
    (unless (symbol? tag) (assertion-violation 'event-fn "expected a symbol" tag))
    (if (null? prefix)
        (lambda (value) (list tag value))
        (lambda (value) (cons tag (append prefix (list value))))))
  (define (with-effects model . effects) (values model effects))
  ;; Keep the low-level Scheme API source compatible. Only the clause
  ;; notation differs from defevent. Both dispatch through match-message.
  (define-syntax event-case
    (lambda (form)
      (define (arm clause)
        (syntax-case clause ()
          [(pat marker guard body more ...)
           (member (syntax->datum #'marker) '(:when (quote when)))
           #'(on pat when guard => body more ...)]
          [(pat body more ...)
           (not (member (syntax->datum #'body) '(:when (quote when))))
           #'(on pat => body more ...)]
          [_ (syntax-violation 'event-case "expected [(tag pattern ...) body ...]" form clause)]))
      (syntax-case form (else)
        [(_ expr clause ... [else first other ...])
         (with-syntax ([(handler ...) (map arm (syntax->list #'(clause ...)))])
           #'(match-message expr handler ... (else => first other ...)))]
        [_ (syntax-violation 'event-case "expected a final [else ...]" form)])))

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
