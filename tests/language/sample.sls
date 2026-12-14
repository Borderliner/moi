(library (sample)
  (export (rename (lambda anonymous) (define declare) (define-model schema))
          twice point make-point point-x point-y value.with.dots)
  (import (chezscheme) (moi state))
  (define-record-type point (fields x y))
  (define value.with.dots 9)
  (define-syntax twice
    (syntax-rules ()
      [(_ expr) ((lambda (v) (+ v v)) expr)])))
