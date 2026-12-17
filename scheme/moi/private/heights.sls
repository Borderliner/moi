(library (moi private heights)
  (export create height offset locate record!)
  (import (chezscheme))

  ;; Store only corrections to the estimate. A sparse Fenwick tree avoids
  ;; touching every item at open, even when jumping deep into a large vector.
  (define-record-type index (fields count estimate known sums))
  (define (create count estimate)
    (make-index count estimate (make-eqv-hashtable) (make-eqv-hashtable)))
  (define (height index row)
    (hashtable-ref (index-known index) row (index-estimate index)))
  (define (low-bit n) (bitwise-and n (- n)))
  (define (record! index row actual)
    (let ([delta (- actual (height index row))] [sums (index-sums index)])
      (unless (zero? delta)
        (hashtable-set! (index-known index) row actual)
        (let loop ([i (+ row 1)])
          (when (<= i (index-count index))
            (hashtable-set! sums i (+ delta (hashtable-ref sums i 0)))
            (loop (+ i (low-bit i))))))))
  (define (offset index end)
    (let loop ([i end] [total (* end (index-estimate index))])
      (if (zero? i) total
          (loop (- i (low-bit i)) (+ total (hashtable-ref (index-sums index) i 0))))))
  ;; Count complete rows before a position. Move one power of two per step.
  (define (locate index y)
    (let ([count (index-count index)] [sums (index-sums index)])
      (let loop ([step (ash 1 (bitwise-length count))] [i 0] [left y])
        (if (zero? step) i
            (let* ([next (+ i step)]
                   [extent (+ (* step (index-estimate index)) (hashtable-ref sums next 0))])
              (if (and (<= next count) (<= extent left))
                  (loop (ash step -1) next (- left extent))
                  (loop (ash step -1) i left))))))))
