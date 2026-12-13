;; Development, live sessions and host tests keep their rich error reports.
(library (moi private diagnostics)
  (export report! release-info last-failure clear-failure!)
  (import (chezscheme) (only (moi private native) log-line))
  (define release-info #f)
  (define (last-failure) #f)
  (define (clear-failure!) (void))
  (define (report! phase event condition)
    (log-line
      (format "Unhandled Scheme error: ~a [~a ~s]"
        (with-output-to-string (lambda () (display-condition condition)))
        phase event))))
