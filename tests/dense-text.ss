;; Synthetic 11-column table with a clipped 7-column window and sidebar.
;; Use whole shaped strings, including decimal signs, Persian and emoji.
(import (chezscheme) (only (moi test) expect) (prefix (moi) m:) (prefix (moi canvas) c:)
        (prefix (moi layout) l:))
(define mark (foreign-procedure "moi_profile" (int) void))
(define stat (foreign-procedure "moi_cache_stat" (int) unsigned-64))
(define uploads (foreign-procedure "moi_texture_uploads" () unsigned-64))
(define data
  (list->vector
    (map (lambda (k) (format "~a.~2,'0d" (div k 100) (mod k 100)))
         (iota (* 11 1200)))))
(define sidebar (map (lambda (i) (format "Channel ~a" i)) (iota 20)))
(define images (map (lambda (i) (c:make-bitmap 512 512 (make-bytevector 1048576 (+ 90 i))))
                    (iota 10)))
(define frame 0)
(define prior #f)
(define reports '())
(define (boundary phase)
  (let ([counts (cons (uploads) (map stat (iota 7)))])
    (when prior (set! reports (cons (map - counts prior) reports)))
    (set! prior counts))
  (mark phase))
(define (label x y s)
  (let ([b (c:measure-text 14 s)])
    (c:label x (- y (* .5 (l:height b))) 14 #xffffff s)))
(define (table row)
  (for-each (lambda (s i) (label 16 (+ 32 (* 32 i)) s)) sidebar (iota 20))
  (label 16 690 "سلام دنیا 🌍")
  (do ([i 0 (+ i 1)]) ((= i 18))
    (do ([j 0 (+ j 1)]) ((= j 7))
      (label (+ 360 (* j 82)) (+ 37 (* i 36))
             (vector-ref data (+ (* 11 (+ row i)) j))))))
(define (draw time)
  (m:clear #x202832)
  (case frame
    [(0) (c:responsive!) (c:window-size! 980 800)]
    [(4) (boundary 0)] ; cold
    [(5) (boundary 1)] ; repeated opens
    [(25) (boundary 2)] ; scroll through overlapping windows
    [(145) (boundary 3)] ; image pressure
    [(165)
     (boundary 4)
     (for-each (lambda (name values)
                 (m:log-line (format "CACHE ~a ~{~a~^ ~}" name values)))
               '(cold warm scroll images) (reverse reports))
     ;; When the cold set fits, the next 20 identical paints should need
     ;; no uploads. Mobile displays at very high density may be pixel-bound.
     (let* ([phases (reverse reports)] [cold (car phases)] [warm (cadr phases)])
       (when (zero? (list-ref cold 6))
         (expect (zero? (list-ref cold 5)))
         (expect (zero? (car warm)))
         (expect (= 2940 (cadr warm)))))
     (expect (<= (stat 7) 2097152))
     (m:log-line (format "CACHE peak-pixels ~a scale ~a" (stat 7) (c:display-scale)))
     (mark 7)])
  (when (<= 4 frame 164)
    (table (cond [(< frame 25) 0] [(< frame 145) (- frame 24)] [else 120]))
    (when (>= frame 145)
      (c:image (list-ref images (mod frame 10)) (l:bounds 64 690 72 72))))
  (set! frame (+ frame 1))
  0)
(m:run-app draw void)
