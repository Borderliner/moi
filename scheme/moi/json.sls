(library (moi json)
  (export parse stringify null-value object object? members ref)
  (import (chezscheme))

  (define null-value 'null)
  (define-record-type (json-object make-object object?) (fields (immutable entries object-entries)))
  (define (members obj)
    (map (lambda (p) (cons (car p) (cdr p))) (object-entries obj)))
  (define (object . entries) (entries->object entries))
  (define (entries->object entries)
    (let ([seen (make-hashtable string-hash string=?)])
      (make-object
        (map (lambda (entry)
               (unless (and (pair? entry) (string? (car entry)))
                 (error 'object "expected a string key and value pair" entry))
               (let ([key (string->immutable-string (car entry))])
                 (when (hashtable-contains? seen key) (error 'object "duplicate key" key))
                 (hashtable-set! seen key #t)
                 (cons key (cdr entry))))
             entries))))
  (define ref
    (case-lambda
      [(obj key) (ref obj key #f)]
      [(obj key default)
       (let ([entry (assoc key (object-entries obj))]) (if entry (cdr entry) default))]))

  (define (digit? c) (and (char? c) (char<=? #\0 c #\9)))
  (define (check-depth depth)
    (when (> depth 128) (error 'json "nesting limit exceeded")))

  (define (parse text)
    (let ([i 0] [n (string-length text)])
      (define (bad reason) (error 'parse reason i))
      (define (peek) (and (< i n) (string-ref text i)))
      (define (take!)
        (unless (< i n) (bad "unexpected end of JSON"))
        (let ([c (string-ref text i)]) (set! i (+ i 1)) c))
      (define (match! c) (and (eqv? (peek) c) (take!)))
      (define (expect! c) (unless (match! c) (bad "unexpected character")))
      (define (space!)
        (when (memv (peek) '(#\space #\tab #\newline #\return)) (take!) (space!)))
      (define (literal! word val) (string-for-each expect! word) val)
      (define (hex!)
        (let loop ([k 4] [v 0])
          (if (zero? k) v
              (let* ([c (take!)]
                     [d (cond [(digit? c) (- (char->integer c) 48)]
                              [(char<=? #\a c #\f) (- (char->integer c) 87)]
                              [(char<=? #\A c #\F) (- (char->integer c) 55)]
                              [else (bad "invalid hexadecimal digit")])])
                (loop (- k 1) (+ (* v 16) d))))))
      (define (unicode!)
        (let ([hi (hex!)])
          (cond [(<= #xd800 hi #xdbff)
                 (expect! #\\) (expect! #\u)
                 (let ([lo (hex!)])
                   (unless (<= #xdc00 lo #xdfff) (bad "invalid surrogate pair"))
                   (integer->char (+ #x10000 (* (- hi #xd800) 1024) (- lo #xdc00))))]
                [(<= #xdc00 hi #xdfff) (bad "unpaired low surrogate")]
                [else (integer->char hi)])))
      (define (escape!)
        (let ([c (take!)])
          (case c
            [(#\\ #\" #\/) c]
            [(#\b) #\backspace] [(#\f) #\page] [(#\n) #\newline]
            [(#\r) #\return] [(#\t) #\tab] [(#\u) (unicode!)]
            [else (bad "invalid escape")])))
      (define (string!)
        (expect! #\")
        (let ([out (open-output-string)])
          (let loop ()
            (let ([c (take!)])
              (cond [(char=? c #\") (get-output-string out)]
                    [(char<? c #\space) (bad "unescaped control character")]
                    [else (put-char out (if (char=? c #\\) (escape!) c)) (loop)])))))
      (define (digits!)
        (unless (digit? (peek)) (bad "expected digit"))
        (let loop () (take!) (when (digit? (peek)) (loop))))
      (define (number!)
        (let ([start i])
          (match! #\-)
          (unless (match! #\0) (digits!))
          (when (match! #\.) (digits!))
          (when (or (match! #\e) (match! #\E))
            (or (match! #\+) (match! #\-))
            (digits!))
          (when (> (- i start) 1024) (bad "number too long"))
          (let ([v (string->number (substring text start i))])
            (unless (and v (finite? v)) (bad "number out of range"))
            v)))
      (define (items! end read-item)
        (take!) (space!)
        (if (match! end) '()
            (let loop ([rev '()])
              (let ([next (cons (read-item) rev)])
                (space!)
                (if (match! end) (reverse next)
                    (begin (expect! #\,) (space!) (loop next)))))))
      (define (value! depth)
        (check-depth depth)
        (space!)
        (case (peek)
          [(#\n) (literal! "null" null-value)]
          [(#\t) (literal! "true" #t)]
          [(#\f) (literal! "false" #f)]
          [(#\") (string!)]
          [(#\[) (list->vector (items! #\] (lambda () (value! (+ depth 1)))))]
          [(#\{) (entries->object
                   (items! #\} (lambda ()
                                 (let ([key (string!)])
                                   (space!) (expect! #\:)
                                   (cons key (value! (+ depth 1)))))))]
          [else (number!)]))
      (let ([v (value! 0)])
        (space!)
        (unless (= i n) (bad "trailing JSON data"))
        v)))

  (define (stringify value)
    (let ([out (open-output-string)])
      (define (emit s) (put-string out s))
      (define (quoted s)
        (emit "\"")
        (string-for-each
          (lambda (c)
            (case c
              [(#\") (emit "\\\"")]
              [(#\\) (emit "\\\\")]
              [else (if (char<? c #\space)
                        (fprintf out "\\u~4,'0x" (char->integer c))
                        (put-char out c))]))
          s)
        (emit "\""))
      (define (separated for-each-item entries action)
        (let ([first? #t])
          (for-each-item
            (lambda (item)
              (if first? (set! first? #f) (emit ","))
              (action item))
            entries)))
      (define (write! v depth)
        (check-depth depth)
        (cond [(eq? v null-value) (emit "null")]
              [(boolean? v) (emit (if v "true" "false"))]
              [(string? v) (quoted v)]
              [(and (real? v) (finite? v) (or (integer? v) (flonum? v)))
               (let ([s (number->string v)])
                 (when (> (string-length s) 1024) (error 'stringify "number too long"))
                 (emit s))]
              [(vector? v)
               (emit "[")
               (separated vector-for-each v (lambda (e) (write! e (+ depth 1))))
               (emit "]")]
              [(object? v)
               (emit "{")
               (separated for-each (object-entries v)
                 (lambda (e) (quoted (car e)) (emit ":") (write! (cdr e) (+ depth 1))))
               (emit "}")]
              [else (error 'stringify "unsupported JSON value" v)]))
      (write! value 0)
      (get-output-string out))))
