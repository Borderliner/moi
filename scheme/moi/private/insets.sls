(library (moi private insets)
  (export observe! refresh!)
  (import (chezscheme) (prefix (moi private reactive) r:))

  ;; A keyboard can cover the same area as a bar. A dependency on the
  ;; combined safe rectangle alone would leave memoized views stale.
  (define local (make-thread-parameter #f))
  (define (observe!)
    (unless (local) (local (r:signal #f 'window-insets)))
    (r:get (local)))
  (define (refresh! revision scale)
    (when (local)
      (let ([prior (r:peek (local))])
        (unless (and prior (= revision (car prior)) (= scale (cdr prior)))
          (r:set-value! (local) (cons revision scale)))))))
