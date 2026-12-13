(library (moi private migrate)
  (export migrate)
  (import (chezscheme))

  ;; Recompiling an application library gives even an unchanged record
  ;; declaration a fresh descriptor. Match the old and new initial models
  ;; first, then rebuild live records with the new constructors.
  (define (migrate before after live)
    (define types (make-eq-hashtable))
    (define (bad) (error 'reload "incompatible model, run moi restart to use the new initial state"))
    (define (simple x)
      (cond [(boolean? x) 'boolean] [(number? x) 'number] [(string? x) 'string]
            [(symbol? x) 'symbol] [(char? x) 'character] [(bytevector? x) 'bytes]
            [(list? x) 'list] [else #f]))
    (define matching (make-eq-hashtable))
    (define (match a b)
      (when (hashtable-contains? matching a) (bad))
      (hashtable-set! matching a #t)
      (compare a b)
      (hashtable-delete! matching a))
    (define (compare a b)
      (cond
        [(and (record? a) (record? b))
         (let* ([old (record-rtd a)] [new (record-rtd b)]
                [fields (record-type-field-names old)])
           (unless (and (eq? (record-type-name old) (record-type-name new))
                        (equal? fields (record-type-field-names new))
                        (not (record-type-parent old)) (not (record-type-parent new))
                        (eq? new (hashtable-ref types old new)))
             (bad))
           (unless (hashtable-contains? types old)
             (hashtable-set! types old new)
             (do ([i 0 (+ i 1)]) ((= i (vector-length fields)))
               (unless (eq? (record-field-mutable? old i) (record-field-mutable? new i)) (bad))
               (match ((record-accessor old i) a) ((record-accessor new i) b)))))]
        [(and (vector? a) (vector? b) (= (vector-length a) (vector-length b)))
         (vector-for-each match a b)]
        [(and (list? a) (list? b))
         (let loop ([xs a] [ys b])
           (when (and (pair? xs) (pair? ys))
             (match (car xs) (car ys))
             (loop (cdr xs) (cdr ys))))]
        [(and (pair? a) (pair? b)) (match (car a) (car b)) (match (cdr a) (cdr b))]
        [(and (simple a) (eq? (simple a) (simple b))) (void)]
        [else (bad)]))
    (define memo (make-eq-hashtable))
    (define (copy value)
      (cond
        [(hashtable-ref memo value #f) => (lambda (item) (if (eq? item memo) (bad) item))]
        [(or (pair? value) (vector? value) (record? value))
         (hashtable-set! memo value memo)
         (let ([new
                (cond
                  [(pair? value) (cons (copy (car value)) (copy (cdr value)))]
                  [(vector? value) (vector-map copy value)]
                  [else
                   (let* ([old (record-rtd value)]
                          [new (or (hashtable-ref types old #f) (bad))]
                          [make (record-constructor (make-record-constructor-descriptor new #f #f))])
                     (apply make
                       (map (lambda (i) (copy ((record-accessor old i) value)))
                            (iota (vector-length (record-type-field-names old))))))])])
           (hashtable-set! memo value new)
           new)]
        [(simple value) value]
        [else (bad)]))
    (match before after)
    (copy live)))
