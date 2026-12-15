;; One frame of geometry, independent of the painter closures and model.
(library (moi private regions)
  (export project hit? key bounds source)
  (import (chezscheme) (prefix (moi layout) l:))
  (define-record-type region
    (fields (immutable name key) (immutable area bounds) (immutable site source)
            local matrix determinant))
  (define (project name site visible local matrix clip opacity)
    (unless (or (string? name) (symbol? name) (and (integer? name) (exact? name)))
      (error 'region "expected a string, symbol or integer key" name))
    (unless (l:bounds? local) (error 'region "expected layout/bounds" local))
    (apply
      (lambda (a b c d tx ty left top right bottom)
        (define det (- (* a d) (* b c)))
        (define (axis m n offset start size lo hi)
          (let* ([origin (+ offset (* m (l:x local)) (* n (l:y local)))]
                 [u (* m (l:width local))] [v (* n (l:height local))]
                 [end (min (+ start size) (+ origin (max u 0) (max v 0)))])
            (values (max start lo (+ origin (min u 0) (min v 0)))
                    (if (negative? hi) end (min hi end)))))
        (let-values ([(x x2) (axis a c tx (l:x visible) (l:width visible) left right)]
                     [(y y2) (axis b d ty (l:y visible) (l:height visible) top bottom)])
          (and (positive? opacity) (not (zero? det)) (< x x2) (< y y2)
               (positive? (l:width local)) (positive? (l:height local))
               (make-region (format "~a" name) (l:bounds x y (- x2 x) (- y2 y)) site local matrix det))))
      (append matrix clip)))
  ;; The outline is axis aligned. Test the actual rotated rectangle.
  (define (hit? r x y)
    (and (l:contains? (bounds r) x y)
         (apply (lambda (a b c d tx ty)
                  (let ([dx (- x tx)] [dy (- y ty)] [det (region-determinant r)])
                    (l:contains? (region-local r)
                      (/ (- (* d dx) (* c dy)) det)
                      (/ (- (* a dy) (* b dx)) det))))
                (region-matrix r)))))
