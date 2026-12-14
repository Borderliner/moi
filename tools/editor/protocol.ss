;; JSON-RPC is byte framed. Use binary ports even on Windows, where a text
;; port could translate newlines or split a UTF-8 character at a pipe read.
(define (obj . kv)
  (let loop ([kv kv] [xs '()])
    (if (null? kv) (apply json:object (reverse xs))
        (loop (cddr kv) (cons (cons (car kv) (cadr kv)) xs)))))
(define (get value . keys)
  (fold-left (lambda (x key) (and (json:object? x) (json:ref x key))) value keys))
(define (rpc-read p)
  (define (line)
    (let loop ([xs '()] [n 0])
      (when (> n 8192) (error 'lsp "oversized header"))
      (let ([c (get-u8 p)])
        (case c
          [(10) (list->string (reverse xs))]
          [(13) (loop xs (+ 1 n))]
          [else (if (eof-object? c) c (loop (cons (integer->char c) xs) (+ 1 n)))]))))
  (let loop ([n #f])
    (let ([s (line)])
      (cond
        [(eof-object? s) s]
        [(equal? "" s)
         (unless (and (fixnum? n) (< 0 n 16777217)) (error 'lsp "invalid Content-Length"))
         (let ([bytes (get-bytevector-n p n)])
           (if (or (eof-object? bytes) (< (bytevector-length bytes) n))
               (eof-object) (json:parse (utf8->string bytes))))]
        [(starts? (string-downcase s) "content-length:")
         (loop (string->number (list->string (filter (lambda (c) (not (char-whitespace? c)))
                                               (string->list (substring s 15 (string-length s)))))))]
        [else (loop n)]))))
(define (rpc-write p response)
  (let ([payload (string->utf8 (json:stringify response))])
    (put-bytevector p (string->utf8 (format "Content-Length: ~d\r\n\r\n" (bytevector-length payload))))
    (put-bytevector p payload)
    (flush-output-port p)))

(define (uri->path uri)
  (unless (starts? uri "file:///") (error 'lsp "expected local file URI"))
  (let* ([bytes (string->utf8 uri)] [n (bytevector-length bytes)] [out (make-bytevector n)])
    (let loop ([i 7] [k 0])
      (cond
        [(>= i n)
         (let ([v (make-bytevector k)])
           (bytevector-copy! out 0 v 0 k)
           (let ([s (utf8->string v)])
             (if (and (> (string-length s) 3) (char=? (string-ref s 2) #\:))
                 (string-append (string (char-upcase (string-ref s 1))) (substring s 2 (string-length s)))
                 s)))]
        [(= 37 (bytevector-u8-ref bytes i))
         (let ([digit (lambda (i) (integer->char (bytevector-u8-ref bytes i)))])
           (bytevector-u8-set! out k (string->number (string (digit (+ i 1)) (digit (+ i 2))) 16))
           (loop (+ i 3) (+ k 1)))]
        [else (bytevector-u8-set! out k (bytevector-u8-ref bytes i)) (loop (+ i 1) (+ k 1))]))))
(define (path->uri path)
  (let ([out (open-output-string)])
    (display (if (starts? path "/") "file://" "file:///") out)
    (for-each (lambda (byte)
                (let ([c (integer->char byte)])
                  (if (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
                          (memv c '(#\- #\_ #\. #\~ #\/ #\:)))
                      (write-char c out) (fprintf out "%~2,'0X" byte))))
              (bytevector->u8-list (string->utf8 path)))
    (get-output-string out)))

;; LSP defaults to UTF-16 code units. Offsets in Chez annotations count
;; scalar values. Clamp positions past the end of a line or an edited file.
(define (units c) (if (> (char->integer c) #xffff) 2 1))
(define (position-of text offset)
  (let loop ([i 0] [line 0] [col 0])
    (if (>= i (min offset (string-length text))) (obj "line" line "character" col)
        (let ([c (string-ref text i)])
          (if (char=? c #\newline) (loop (+ i 1) (+ line 1) 0)
              (loop (+ i 1) line (+ col (units c))))))))
(define (offset-of text position)
  (let ([row (get position "line")] [column (get position "character")])
    (let loop ([i 0] [line 0] [col 0])
      (cond
        [(or (= i (string-length text)) (and (= row line) (>= col column))) i]
        [(char=? (string-ref text i) #\newline)
         (if (= row line) i (loop (+ i 1) (+ line 1) 0))]
        [else (loop (+ i 1) line (+ col (units (string-ref text i))))]))))
(define (span b i j)
  (let ([s (buffer-text b)]) (obj "start" (position-of s i) "end" (position-of s j))))
(define (location b i j)
  (obj "uri" (path->uri (buffer-path b)) "range" (span b i j)))
(define (decl-location d)
  (let ([a (decl-token d)]) (location (decl-source d) (start a) (end a))))
(define (change-text text change)
  (let ([r (get change "range")] [new (get change "text")])
    (if r (string-append (substring text 0 (offset-of text (get r "start")))
                         new (substring text (offset-of text (get r "end")) (string-length text)))
        new)))
