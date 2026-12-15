;; Numeric inputs are checked before sorting. Nearest ranks apply to frames,
;; while comparison baselines average the two middle observations for even N.
(define (metric-path name)
  (ensure (option name) "Supply --~a" name)
  (absolute (option name)))
(define (valid-number? x) (and (real? x) (finite? x) (>= x 0)))
(define (measurement x name)
  (ensure (valid-number? x) "Invalid ~a" name) x)
(define (median ls)
  (let ([v (list-sort < ls)] [n (length ls)])
    (ensure (> n 0) "Empty measurement")
    (/ (+ (list-ref v (div (- n 1) 2)) (list-ref v (div n 2))) 2.0)))
(define (quantile ls p)
  (ensure (pair? ls) "Empty measurement")
  (list-ref (list-sort < ls) (- (ceiling (/ (* p (length ls)) 100)) 1)))
(define (rounded n digits)
  (let ([k (expt 10.0 digits)]) (/ (round (* n k)) k)))
(define (csv-data file)
  (let* ([rows (lines file)] [fields (lambda (s) (map (lambda (v) (replace v "\"" "")) (split s ",")))]
         [labels (fields (car rows))])
    (map (lambda (s) (apply obj (map cons labels (fields s)))) (cdr rows))))
(define (table rows)
  (ensure (pair? rows) "Empty report")
  (let* ([fields (keys (car rows))]
         [value (lambda (x) (cond [(not x) ""] [(string? x) x] [else (number->string x)]))]
         [csv (cons (join fields ",") (map (lambda (r) (join (map (lambda (k) (value (ref r k))) fields) ",")) rows))])
    (for-each (lambda (line) (printf "~a\n" line)) csv)
    (when output (write-lines output csv))))
