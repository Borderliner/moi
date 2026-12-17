(library (moi private awake)
  (export make-awake-requests)
  (import (chezscheme))

  ;; Keep identifiers on the Scheme side. Only transitions between zero
  ;; and one owner need to cross the host boundary. Failed calls can retry.
  (define (make-awake-requests apply-policy)
    (let ([owners (make-hashtable equal-hash equal?)])
      (lambda (key enabled?)
        (unless (and (or (symbol? key) (fixnum? key)
                         (and (string? key) (positive? (string-length key))))
                     (boolean? enabled?))
          (error 'keep-awake! "expected a symbol, fixnum or nonempty string and a boolean"))
        (and apply-policy
             (cond [(eq? enabled? (hashtable-contains? owners key)) #t]
                   [enabled?
                    (and (or (positive? (hashtable-size owners)) (apply-policy #t))
                         (begin (hashtable-set! owners (if (string? key) (string-copy key) key) #t) #t))]
                   [else
                    (and (or (> (hashtable-size owners) 1) (apply-policy #f))
                         (begin (hashtable-delete! owners key) #t))]))))))
