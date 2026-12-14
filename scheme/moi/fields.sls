(library (moi fields)
  (export field-ref)
  (import (chezscheme))

  ;; A field belongs to its actual descriptor, even if another library
  ;; declares a record with the same name or a reload changes its layout.
  ;; An accessor can refer back to its descriptor. An ephemeron lets both
  ;; go when the program stops using that version of the record.
  (define readers (make-thread-parameter #f))
  (define (accessors type)
    (let ([table (make-eq-hashtable)])
      (let visit ([t type])
        (when (record-type-parent t) (visit (record-type-parent t)))
        (let ([names (record-type-field-names t)])
          (do ([i 0 (+ i 1)]) ((= i (vector-length names)))
            (hashtable-set! table (vector-ref names i) (record-accessor t i)))))
      table))

  (define field-ref
    (case-lambda
      [(value name) (field-ref value name #f)]
      [(value name location)
       (define (fail message . details)
         (apply assertion-violation 'field-ref
           (if location (format "~a: ~a" location message) message) name details))
       (unless (symbol? name) (fail "expected a field name"))
       (unless (record? value) (fail "expected a non-opaque record"))
       (unless (readers) (readers (make-ephemeron-eq-hashtable)))
       (let* ([type (record-rtd value)]
              [table (or (hashtable-ref (readers) type #f)
                         (let ([new (accessors type)])
                           (hashtable-set! (readers) type new)
                           new))]
              [read (hashtable-ref table name #f)])
         (unless read (fail "unknown field" (record-type-name type)))
         (read value))])))
