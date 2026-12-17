(library (moi private embedded)
  (export make-host sync! receive)
  (import (chezscheme) (prefix (moi view tree) v:) (prefix (moi layout) l:) (prefix (moi json) json:))

  ;; An incarnation lasts exactly as long as a keyed node with the same
  ;; provider and placement. Never route a queued event by user key alone.
  (define-record-type (host new-host host?)
    (fields send (mutable serial) (mutable bindings) (mutable scene)))
  (define (make-host send) (new-host send 0 '() '()))
  (define (sync! h tree scale)
    (define next '())
    (define dock #f)
    (define (pixel n) (exact (round (* n scale))))
    (define (rect b)
      (list (pixel (l:x b)) (pixel (l:y b))
            (pixel (+ (l:x b) (l:width b))) (pixel (+ (l:y b) (l:height b)))))
    (define (describe n)
      (let* ([config (v:node-value n)] [type (car config)] [docked? (caddr config)]
             [identity (list (v:node-id n) type docked?)]
             [old (assoc identity (host-bindings h))]
             [id (if old (cadr old)
                     (begin (host-serial-set! h (+ (host-serial h) 1)) (host-serial h)))])
        (when docked?
          (when dock (error 'native-dock "only one bottom dock can be mounted"))
          (set! dock #t))
        (set! next (cons (list identity id (v:node-key n)) next))
        (list->vector
          (append (list id type (cadr config) docked? (eq? (v:node-direction n) 'rtl)
                        (v:native-visible? tree n))
                  (rect (v:node-bounds n)) (rect (v:node-visible-bounds n))))))
    (let ([scene (map describe (filter (lambda (n) (eq? (v:node-role n) 'native-view)) (v:nodes tree)))])
      (unless (equal? scene (host-scene h))
        (let ([bytes (string->utf8 (json:stringify (list->vector scene)))])
          (when (or (> (length scene) 64) (> (bytevector-length bytes) 262144))
            (error 'native-view "scene exceeds 64 views or 256 KiB"))
          (unless (positive? ((host-send h) bytes (bytevector-length bytes)))
            (error 'native-view "Android rejected view scene"))
          (host-bindings-set! h next)
          (host-scene-set! h scene)))))
  (define (receive h message)
    (let* ([parts (vector->list (json:parse message))]
           [slot (find (lambda (x) (= (cadr x) (car parts))) (host-bindings h))])
      (and slot (cons* 'native-view (caddr slot) (cdr parts))))))
