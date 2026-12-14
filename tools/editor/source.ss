;; Source offsets in this file are Unicode scalar offsets, including CRs.
;; Keep delimiters, comments and literal text in the original buffer.
(define (string-map proc s) (list->string (map proc (string->list s))))
(define (filter-map proc xs) (filter values (map proc xs)))
(define (starts? s prefix)
  (and (>= (string-length s) (string-length prefix))
       (string=? (substring s 0 (string-length prefix)) prefix)))
(define (join strings sep)
  (if (null? strings) ""
      (apply string-append (car strings)
        (map (lambda (s) (string-append sep s)) (cdr strings)))))
(define (slashes s) (string-map (lambda (c) (if (char=? c #\\) #\/ c)) s))
(define (path+ root name) (string-append root (if (char=? #\/ (string-ref root (- (string-length root) 1))) "" "/") name))
(define (source-text name)
  (call-with-port (open-file-input-port name)
    (lambda (p) (let ([b (get-bytevector-all p)]) (if (eof-object? b) "" (utf8->string b))))))
(define (source-files path extensions)
  (cond
    [(file-symbolic-link? path) '()]
    [(file-directory? path)
     (apply append
       (map (lambda (file)
              (if (or (starts? file ".") (member file '("assets" "build" "dist" "node_modules" "target")))
                  '() (source-files (path+ path file) extensions)))
            (list-sort string<? (directory-list path))))]
    [(and (file-regular? path) (member (path-extension path) extensions)) (list path)]
    [else '()]))

(define (start a) (source-object-bfp (annotation-source a)))
(define (end a) (source-object-efp (annotation-source a)))
(define (raw a) (if (annotation? a) (annotation-stripped a) a))
(define (children a)
  (if (and (annotation? a) (list? (annotation-expression a))) (annotation-expression a) '()))
(define (head a) (let ([xs (children a)]) (and (pair? xs) (raw (car xs)))))
(define (nth xs n) (and (list? xs) (> (length xs) n) (list-ref xs n)))
(define (id a) (and (symbol? (raw a)) (symbol->string (raw a))))
(define (literal? a)
  (memq (head a) '(quote quasiquote syntax quasisyntax)))
(define-record-type buffer (fields path text forms errors))
(define-record-type issue (fields from to message))
(define (message e)
  (let ([m (if (message-condition? e)
               (guard (ignored [else (condition-message e)])
                 (apply format (condition-message e)
                        (if (irritants-condition? e) (condition-irritants e) '())))
               (with-output-to-string (lambda () (display-condition e))))])
    (if (starts? m "<repl>: ") (substring m 8 (string-length m)) m)))

(define (read-buffer path text)
  (let* ([p (open-string-input-port text)]
         [sfd (make-source-file-descriptor path (open-bytevector-input-port (string->utf8 text)) #t)])
    (let loop ([fp 0] [forms '()])
      (guard (e [else
                 (let ([at (min (string-length text) (max fp (- (port-position p) 1)))])
                   (make-buffer path text (reverse forms)
                     (list (make-issue at (min (string-length text) (+ at 1)) (message e)))))])
        (let-values ([(x next) (get-datum/annotations p sfd fp)])
          (if (eof-object? x) (make-buffer path text (reverse forms) '())
              (loop next (cons x forms))))))))

(define (library-form b)
  (let ([first (nth (buffer-forms b) 0)]) (and (eq? (head first) 'library) first)))
(define (imports b)
  (let ([lib (library-form b)])
    (if lib (nth (children lib) 3) (nth (buffer-forms b) 0))))
(define (body b)
  (let ([lib (library-form b)])
    (cond [lib (let ([xs (children lib)]) (if (< (length xs) 4) '() (list-tail xs 4)))]
          [(eq? (head (imports b)) 'import) (cdr (buffer-forms b))]
          [else (buffer-forms b)])))

;; Format whitespace between annotated datums. Non-whitespace gaps contain
;; comments, reader directives or skipped datums and are kept byte-for-byte.
(define (format-buffer b)
  (define text (buffer-text b))
  (define out (open-output-string))
  (define (copy i j) (display (substring text i j) out))
  (define (gap i j space? indent)
    (let loop ([k i] [line #f])
      (cond
        [(= k j)
         (cond [line (copy i line) (display (make-string indent #\space) out)]
               [space? (write-char #\space out)])]
        [(char=? (string-ref text k) #\newline) (loop (+ k 1) (+ k 1))]
        [(char-whitespace? (string-ref text k)) (loop (+ k 1) line)]
        [else (copy i j)])))
  (define (emit a indent)
    (let ([xs (children a)] [i (start a)] [j (end a)])
      (if (or (literal? a) (null? xs) (not (for-all annotation? xs))
              (not (memv (string-ref text i) '(#\( #\[))))
          (copy i j)
          (begin
            (copy i (+ i 1))
            (let loop ([k (+ i 1)] [rest xs] [first? #t])
              (if (null? rest)
                  (begin (gap k (- j 1) #f indent) (copy (- j 1) j))
                  (let ([item (car rest)])
                    (gap k (start item) (not first?) (+ indent 2))
                    (emit item (+ indent 2))
                    (loop (end item) (cdr rest) #f))))))))
  (let loop ([i 0] [rest (buffer-forms b)])
    (cond
      [(pair? rest)
       (gap i (start (car rest)) (> i 0) 0)
       (emit (car rest) 0)
       (loop (end (car rest)) (cdr rest))]
      [else
       (copy i (string-length text))
       (get-output-string out)])))
