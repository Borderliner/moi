(import (chezscheme))
;; strip-fasl-file only accepts ordinary FASL. Windows boots can mix ordinary
;; entries with VFASL. Decode the Chez 10.4.1 envelope without executing either.
(define (read-byte p)
  (let ([b (get-u8 p)])
    (when (eof-object? b) (error 'boot "truncated entry"))
    b))

(define (read-size p)
  (let loop ([n 0])
    (let* ([b (read-byte p)] [n (+ (* 128 n) (bitwise-and b 127))])
      (if (< b 128) n (loop n)))))

(define (unpack entry)
  (let* ([p (open-bytevector-input-port entry)]
         [compression (read-byte p)]
         [kind (read-byte p)]
         [payload (case compression
                    [(44) (get-bytevector-all p)]
                    [(45 46)
                     (let* ([n (read-size p)] [src (get-bytevector-all p)])
                       (#%$bytevector-uncompress src 0 (bytevector-length src) n
                         (if (= compression 45) 0 1)))]
                    [else (error 'boot "unknown compression" compression)])])
    (case kind
      [(100) payload]
      [(101)
       ;; VFASL stores strings as 32-bit tagged characters. Retain the ASCII
       ;; subset used by the probes, keeping boundaries between distinct strings.
       (let* ([n (div (bytevector-length payload) 4)] [text (make-bytevector n 0)])
         (do ([i 0 (+ i 1)]) ((= i n) text)
           (let ([word (bytevector-u32-ref payload (* i 4) (endianness little))])
             (when (and (< word #x8000) (= (bitwise-and word 255) #x16))
               (bytevector-u8-set! text i (div word 256))))))]
      [else (error 'boot "unknown entry kind" kind)])))

(define (decode path)
  (let ([p (open-file-input-port path)]
        [out (open-file-output-port (string-append path ".raw") (file-options no-fail))])
    (let loop ([seen? #f])
      (let ([tag (get-u8 p)])
        (if (eof-object? tag)
          (unless seen? (error 'boot "no boot entries" path))
          (case tag
            [(0)
             (unless (equal? (get-bytevector-n p 7) #vu8(0 0 0 99 104 101 122))
               (error 'boot "bad header" path))
             (read-size p) (read-size p)
             (unless (= (read-byte p) 40) (error 'boot "bad dependencies" path))
             (let skip () (unless (= (read-byte p) 41) (skip)))
             (loop seen?)]
            [(35 36 37)
             (let* ([size (read-size p)] [entry (get-bytevector-n p size)])
               (unless (= (bytevector-length entry) size) (error 'boot "short entry" path))
               (put-bytevector out (unpack entry))
               (put-u8 out 0))
             (loop #t)]
            [else (error 'boot "unknown record" tag)]))))
    (close-port p)
    (close-port out)))

(let ([args (command-line-arguments)])
  (when (member "--native" args)
    (vfasl-convert-file (car args) (cadr args) '("petite")))
  (for-each decode (remove "--native" args)))
