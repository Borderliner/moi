(import (chezscheme) (only (moi test) expect) (prefix (moi private workers) w:) (prefix (moi async) a:) (probe))

;; Exercise code on the owner and three peers while short-lived threads
;; release their allocation areas. A sleeping owner can miss this race.
(run-probe
  (lambda ()
    (define owner (get-thread-id))
    (define end (+ (real-time) 18000))
    (define count 0)
    (define (receive e)
      (expect (= owner (get-thread-id)))
      (when (eq? (caddr e) 'failed) (raise (cadddr e)))
      (expect (and (eq? (caddr e) 'done) (= (cadr e) (cadddr e))))
      (set! count (+ 1 count)))
    (w:with-workers
      (lambda ()
        (do ([batch 0 (+ batch 1)]) ((= batch 4))
          (do ([i 0 (+ i 1)]) ((= i 32))
            (let ([key (+ (* batch 32) i)])
              ((a:perform key
                 (lambda (report cancelled?)
                   (expect (not (= owner (get-thread-id))))
                   (let loop ([n (+ 50000 (* (mod key 4) 10000))])
                     (if (zero? n) key (loop (- n 1))))))
               receive)))
          (let poll ()
            (w:poll-workers!)
            (when (< count (* (+ batch 1) 32))
              (expect (< (real-time) end))
              (poll))))))
    (expect (= count 128))))
