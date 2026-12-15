(define csv
  (cons "interval,limit_ms,elapsed_ms,waits,current_uA,voltage_mV"
        (flat-map (lambda (i) (map (lambda (n)
          (format "~a,~a,~a,~a,-100000,4000" i (if (member i '(0 3)) 100 500) (* 5000 n) n))
          (iota 13))) (iota 4))))
(define args (list "test" "--suite" "idle-summary" "--source" (tmp "idle.csv")))
(write-lines (tmp "idle.csv") csv)
(has (apply moi args) "400.0,6.67")
(write-lines (tmp "idle.csv") (cons (car csv) (cons (cadr csv) (cdddr csv))))
(apply bad "Sampling gap" args)
