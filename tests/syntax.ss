(import (chezscheme) (prefix (moi) moi:) (only (moi private native) mock!))

(define (syntax-error? form)
  (guard (e [(syntax-violation? e) #t])
    (expand form (environment '(chezscheme) '(moi state)))
    #f))
(define calls 0)
(define (handle input)
  (moi:event-case (begin (set! calls (+ calls 1)) input)
    [(start) 'ready]
    [(rename message payload) (list payload message)]
    [(timer key dt) (values key dt)]
    [else 'ignored]))
(assert (equal? (handle '(rename 7 "tea")) '("tea" 7)))
(assert (= calls 1))
(assert (eq? (handle '(start)) 'ready))
(let-values ([(key dt) (handle '(timer rest .5))])
  (assert (and (eq? key 'rest) (= dt .5))))
(for-each (lambda (ev) (assert (eq? (handle ev) 'ignored)))
  '(#f () (stop) (rename) (rename 2) (rename 1 2 3) (rename 1 . 2) (start bad)))
(assert (syntax-error? '(event-case msg [(a x x) x] [else 0])))
(assert (syntax-error? '(event-case msg [(a) 1] [(a x) x] [else 0])))
(assert (syntax-error? '(event-case msg [(start) 1])))

(define history '())
(define (record v) (set! history (cons v history)) v)
(mock! 'haptic (lambda () (record 'buzz)))
(let-values ([(next actions)
              (moi:effects (record 1)
                [(record 2) (moi:dispatch (list 'ready (record 3)))]
                [(record #f) (error 'test "disabled effect evaluated")]
                [(record 4) (moi:haptic-effect)])])
  (assert (= 1 next))
  (assert (equal? (reverse history) '(1 2 3 #f 4)))
  (for-each (lambda (act) (act record)) actions)
  (assert (equal? (reverse history) '(1 2 3 #f 4 (ready 3) buzz))))
(let-values ([(next actions) (moi:effects 'idle)])
  (assert (and (eq? next 'idle) (null? actions))))
(display "PASS event patterns and conditional effects\n")
