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
              (loop next (cons (if (equal? (path-extension path) "moi") (group-patterns x) x) forms))))))))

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

;; Markers belong only to the direct clauses of defevent and match.
;; In particular a named let can also be called match.
(define (clause-kind form item)
  (let ([xs (children form)])
    (case (head form)
      [(defevent) (and (>= (length xs) 4) (memq item (cdddr xs))
                       (case (head item) [(on) 'on] [(else) 'fallback] [else #f]))]
      [(match) (and (>= (length xs) 3) (memq item (cddr xs))
                    (eq? (head (car (last-pair xs))) 'else)
                    (if (eq? (head item) 'else) 'fallback 'pattern))]
      [else #f])))
(define (guard-marker kind xs)
  (and kind (not (eq? kind 'fallback))
       (let ([token (nth xs (if (eq? kind 'on) 2 1))])
         (and (eq? (raw token) 'when) token))))
(define (result-marker kind xs guard)
  (and kind
       (let ([token (nth xs (+ (if (eq? kind 'on) 2 1) (if guard 2 0)))])
         (and (eq? (raw token) '=>) token))))

;; Format whitespace between annotated datums. Use the actual header nodes
;; so nested import sets, quoted data and application calls stay intact.
(define exports-per-line 5)
(define (format-buffer b)
  (define text (buffer-text b))
  (define out (open-output-string))
  (define lib (library-form b))
  (define exports (nth (children lib) 2))
  (define header (imports b))
  (define (multiple? form) (> (length (children form)) 2))
  (define split-import? (and (eq? (head header) 'import) (multiple? header)))
  (define export-renames
    (if (eq? (head exports) 'export)
        (filter (lambda (a) (eq? (head a) 'rename)) (cdr (children exports)))
        '()))
  (define split-export?
    (and (eq? (head exports) 'export) (or (multiple? exports) (exists multiple? export-renames))))
  (define eol
    (let loop ([i 0])
      (cond [(= i (string-length text)) "\n"]
            [(char=? (string-ref text i) #\newline) "\n"]
            [(char=? (string-ref text i) #\return)
             (if (and (< (+ i 1) (string-length text))
                      (char=? (string-ref text (+ i 1)) #\newline)) "\r\n" "\r")]
            [else (loop (+ i 1))])))
  (define (copy i j) (display (substring text i j) out))
  ;; Reflow ordinary line breaks between exports, but keep comments,
  ;; skipped datums and blank lines as boundaries between groups.
  (define (joinable? i j)
    (let loop ([k i] [break? #f])
      (or (= k j)
          (let ([c (string-ref text k)])
            (cond [(char=? c #\return)
                   (and (not break?)
                        (loop (if (and (< (+ k 1) j) (char=? (string-ref text (+ k 1)) #\newline))
                                  (+ k 2) (+ k 1)) #t))]
                  [(char=? c #\newline) (and (not break?) (loop (+ k 1) #t))]
                  [else (and (char-whitespace? c) (loop (+ k 1) break?))])))))
  ;; Preserve comments, skipped datums and blank lines. Only replace the
  ;; whitespace immediately before an entry, inserting a break if needed.
  (define (line-gap i j indent)
    (let loop ([k j])
      (cond [(= k i) (display eol out)]
            [(memv (string-ref text (- k 1)) '(#\newline #\return)) (copy i k)]
            [(char-whitespace? (string-ref text (- k 1))) (loop (- k 1))]
            [else (copy i k) (display eol out)]))
    (display (make-string indent #\space) out))
  (define (gap i j space? indent)
    (let loop ([k i] [line #f])
      (cond
        [(= k j)
         (cond [line (copy i line) (display (make-string indent #\space) out)]
               [space? (write-char #\space out)])]
        [(char=? (string-ref text k) #\newline) (loop (+ k 1) (+ k 1))]
        [(char-whitespace? (string-ref text k)) (loop (+ k 1) line)]
        [else (copy i j)])))
  (define (emit a indent kind)
    (let* ([xs (children a)] [i (start a)] [j (end a)]
           [guard (guard-marker kind xs)]
           [arrow (result-marker kind xs guard)]
           [split? (and arrow (or guard (eq? kind 'on)))]
           [body (and split? (cdr (memq arrow xs)))]
           [lines (and (not (literal? a)) (extension-break b a))]
           [grouped? (or (and split-export? (eq? a exports)) (memq a export-renames))]
           [multiline? (and grouped? (or (> (length xs) (+ exports-per-line 1))
                                         (and (eq? a exports) (pair? export-renames))))])
      (if (or (literal? a) (null? xs) (not (for-all annotation? xs))
              (not (memv (string-ref text i) '(#\( #\[ #\{))))
          (copy i j)
          (begin
            (copy i (+ i 1))
            (let loop ([k (+ i 1)] [rest (if (char=? (string-ref text i) #\{) (cdr xs) xs)] [previous #f] [count 0])
              (if (null? rest)
                  (begin (gap k (- j 1) #f indent) (copy (- j 1) j))
                  (let* ([item (car rest)]
                         [child-kind (clause-kind a item)]
                         [result? (and body (memq item body))]
                         [offset (cond [result? 5] [(and guard (eq? previous guard)) 7] [else 2])]
                         [entry? (and grouped? previous)]
                         [wrap? (and entry?
                                     (or (and multiline? (zero? count))
                                         (= count exports-per-line)
                                         (memq item export-renames) (memq previous export-renames)
                                         (not (joinable? k (start item)))))])
                    (cond
                      [(or wrap? child-kind (memq item (or lines '())) (and split? (or (eq? item guard) (eq? item arrow))))
                       (line-gap k (start item) (+ indent 2))]
                      [(and result? (not (eq? previous arrow)))
                       (line-gap k (start item) (+ indent offset))]
                      [(and split? (eq? previous arrow) (joinable? k (start item)))
                       (write-char #\space out)]
                      [entry? (write-char #\space out)]
                      [(and previous
                            (or (and split-import? (eq? a header))
                                (and (eq? a lib) (or split-import? split-export?)
                                     (or (eq? item exports) (eq? item header) (eq? previous header)))))
                       (line-gap k (start item) (+ indent 2))]
                      [else (gap k (start item) previous (+ indent 2))])
                    (emit item (+ indent offset) child-kind)
                    (loop (end item) (cdr rest) item
                          (cond [wrap? 1] [entry? (+ count 1)] [else 0])))))))))
  (let loop ([i 0] [rest (buffer-forms b)])
    (cond
      [(pair? rest)
       (if (and (not lib) split-import? (= i (end header)))
           (line-gap i (start (car rest)) 0)
           (gap i (start (car rest)) (> i 0) 0))
       (emit (car rest) 0 #f)
       (loop (end (car rest)) (cdr rest))]
      [else
       (copy i (string-length text))
       (get-output-string out)])))
