;; While a user is typing, recover the containing forms for navigation.
;; Only the unmodified buffer feeds diagnostics or formatting.
(define (repair b)
  (define s (buffer-text b))
  (define n (string-length s))
  (if (null? (buffer-errors b)) b
      (let loop ([i 0] [stack '()] [mode 'plain])
        (if (>= i n)
            (if (null? stack) b
                (let* ([tail (string-append "\n" (list->string stack))]
                       [copy (read-buffer (buffer-path b) (string-append s tail))])
                  (make-buffer (buffer-path b) s (buffer-forms copy) (buffer-errors b))))
            (let ([c (string-ref s i)])
              (cond
                [(eq? mode 'comment) (loop (+ i 1) stack (if (char=? c #\newline) 'plain mode))]
                [(char=? c #\\) (loop (+ i 2) stack mode)]
                [(char=? c #\") (loop (+ i 1) stack (if (eq? mode 'plain) 'string 'plain))]
                [(eq? mode 'string) (loop (+ i 1) stack mode)]
                [(char=? c #\;) (loop (+ i 1) stack 'comment)]
                [(memv c '(#\( #\[)) (loop (+ i 1) (cons (if (char=? c #\() #\) #\]) stack) mode)]
                [(and (pair? stack) (char=? c (car stack))) (loop (+ i 1) (cdr stack) mode)]
                [else (loop (+ i 1) stack mode)]))))))

(define (token-bounds b pos)
  (define s (buffer-text b))
  (define (part? i)
    (and (<= 0 i) (< i (string-length s))
         (let ([c (string-ref s i)])
           (not (or (char-whitespace? c) (memv c '(#\( #\) #\[ #\] #\" #\; #\' #\, #\x60)))))))
  (cons (let loop ([i pos]) (if (part? (- i 1)) (loop (- i 1)) i))
        (let loop ([i pos]) (if (part? i) (loop (+ i 1)) i))))
(define (word b pos)
  (let* ([p (token-bounds b pos)] [s (buffer-text b)])
    (let loop ([i pos])
      (if (or (= i (cdr p)) (char=? (string-ref s i) #\.))
          (substring s (car p) i) (loop (+ i 1))))))
(define (target b pos)
  (let* ([xs (at-bindings b pos)] [name (word b pos)])
    (or (resolve xs name)
        (let ([path (ancestors b pos)])
          (find (lambda (d) (memq (decl-token d) path))
                (map cdr xs))))))
(define (docstring d)
  (let* ([f (decl-form d)] [xs (children f)] [s (raw (nth xs 2))])
    (if (and (string? s) (memq (head f) '(def defn define)) (>= (length xs) 4)) s "")))
(define (arglists d)
  (define f (decl-form d))
  (define xs (children f))
  (define name (nth xs 1))
  (define (params rest)
    (cond [(null? rest) '()]
          [(string? (raw (car rest))) (params (cdr rest))]
          [(eq? (raw (car rest)) 'case)
           (filter-map (lambda (p) (raw (nth (children p) 0))) (cdr rest))]
          [(list? (raw (car rest))) (list (raw (car rest)))]
          [else '()]))
  (cond
    [(memq (head f) '(defn defevent defview)) (params (cddr xs))]
    [(type? d) (list (map raw (decl-fields d)))]
    [(and (pair? (raw name)) (memq (head f) '(define define-control define-component)))
     (let ([args (cdr (raw name))])
       (list (let loop ([args args])
               (cond [(null? args) '()] [(pair? args) (cons (car args) (loop (cdr args)))]
                     [else (list '& args)]))))]
    [(decl-value d)
     (let* ([a (decl-value d)] [ys (children a)])
       (case (head a)
         [(lambda fn) (params (cdr ys))]
         [(case-lambda) (filter-map (lambda (p) (raw (nth (children p) 0))) (cdr ys))]
         [else '()]))]
    [else '()]))
(define (label name args) (format "~s" (cons (string->symbol name) args)))
(define (detail name d)
  (let ([params (arglists d)])
    (if (pair? params) (join (map (lambda (args) (label name args)) params) "\n")
        (format "~a · ~a" name (or (head (decl-form d)) 'binding)))))
(define (signatures b pos)
  (let* ([forms (ancestors b pos)]
         [call (find (lambda (a) (and (symbol? (head a)) (< pos (end a)))) forms)]
         [name (and call (symbol->string (head call)))]
         [d (and name (lookup (at-bindings b pos) name))]
         [args (if d (arglists d) '())])
    (if (null? args) 'null
        (let* ([n (length (filter (lambda (a) (< (end a) pos)) (cdr (children call))))]
               [active (let loop ([xs args] [i 0])
                         (cond [(null? xs) 0] [(< n (length (car xs))) i] [else (loop (cdr xs) (+ i 1))]))])
          (obj "signatures"
               (list->vector
                 (map (lambda (params)
                        (obj "label" (label name params) "documentation" (docstring d)
                             "parameters" (list->vector
                                            (map (lambda (x) (obj "label" (format "~s" x))) params))))
                      args))
               "activeSignature" active "activeParameter" n)))))
(define (expansion b pos)
  (guard (e [else #f])
    (let* ([a (find (lambda (a) (and (inside? a pos) (symbol? (head a)))) (ancestors b pos))]
           [d (and a (lookup (bindings b) (symbol->string (head a))))])
      (and d (eq? 'define-syntax (head (decl-form d)))
           (starts? (buffer-path (decl-source d)) (string-append scheme-root "/"))
           (let ([out (open-output-string)])
             (parameterize ([print-gensym #f] [pretty-line-length 80])
               (pretty-print (expand-source a (editor-environment b)) out))
             (get-output-string out))))))
(define (hover b pos)
  (let* ([name (word b pos)] [d (target b pos)])
    (if (not d) 'null
        (let* ([text (detail name d)] [doc (docstring d)]
               [more (and (eq? 'define-syntax (head (decl-form d))) (expansion b pos))])
          (obj "contents"
            (obj "kind" "markdown" "value"
              (string-append "~~~scheme\n" text "\n~~~\n\n" doc
                (if more
                    (string-append "\n\n**Chez expansion**\n\n~~~scheme\n"
                      (if (> (string-length more) 3000) (string-append (substring more 0 3000) "\n…") more)
                      "\n~~~") ""))))))))
(define (completions b pos)
  (define bounds (token-bounds b pos))
  (define fragment (substring (buffer-text b) (car bounds) pos))
  (define parts (reverse (split-dots fragment)))
  (define prefix (car parts))
  (define xs (at-bindings b pos))
  (define type (and (pair? (cdr parts)) (receiver xs (reverse (cdr parts)) #t)))
  (define seen (make-hashtable string-hash string=?))
  (define range (span b (- pos (string-length prefix)) (cdr bounds)))
  (define (item name kind info doc)
    (and (starts? name prefix) (not (hashtable-contains? seen name))
         (begin
           (hashtable-set! seen name #t)
           (obj "label" name "kind" kind "detail" info "documentation" doc
                "textEdit" (obj "range" range "newText" name)))))
  (cond
    [(exists literal? (ancestors b pos)) '#()]
    [type
     (list->vector
       (filter-map (lambda (f) (and (id f) (item (id f) 5 (id (decl-token type)) ""))) (decl-fields type)))]
    [(pair? (cdr parts)) '#()]
    [else
     (list->vector
       (filter-map
         (lambda (p)
           (let ([name (car p)] [d (cdr p)])
             (and (starts? name prefix)
                  (item name (cond [(type? d) 22] [(pair? (arglists d)) 3] [else 6])
                        (detail name d) (docstring d)))))
         xs))]))

(define (same-decl? d other)
  (and d other (equal? (buffer-path (decl-source d)) (buffer-path (decl-source other)))
       (= (start (decl-token d)) (start (decl-token other)))))
(define (references b pos include?)
  (define d (target b pos))
  (define hits (if (and d include?) (list (decl-location d)) '()))
  (define (search buf)
    (define xs (bindings buf))
    (define names (map car (filter (lambda (p) (same-decl? d (cdr p))) xs)))
    (define key (id (decl-token d)))
    (walk-identifiers buf
      (lambda (a stack)
        (let* ([name (id a)] [parts (reverse (split-dots name))])
          (when (and (not (and (eq? buf (decl-source d)) (= (start a) (start (decl-token d)))))
                     (or (member name names) (member key parts) (member (car (reverse parts)) names)))
            (let ([scope (append (locals buf stack (start a)) xs)])
              (let loop ([path (reverse parts)] [text ""] [at (start a)])
                (when (pair? path)
                  (let* ([part (car path)] [here (string-append text part)] [to (+ at (string-length part))])
                    (when (same-decl? d (resolve scope here))
                      (set! hits (cons (location buf at to) hits)))
                    (loop (cdr path) (string-append here ".") (+ to 1)))))))))))
  (when d
    (let ([visited (make-hashtable string-hash string=?)])
      (define (visit path)
        (unless (hashtable-contains? visited path)
          (hashtable-set! visited path #t)
          (guard (e [else (void)]) (search (get-buffer path)))))
      (for-each
        (lambda (open)
          (visit (buffer-path open))
          (let ([root (project-root open)])
            (when (and (not (hashtable-contains? visited root))
                       (or (file-regular? (path+ root "moi.json"))
                           (and (equal? "moi" (path-extension (buffer-path open)))
                                (not (equal? root (path-parent root))))))
              (hashtable-set! visited root #t)
              (for-each visit (source-files root '("moi" "sls" "ss"))))))
        (vector->list (hashtable-values opened)))))
  (list->vector (reverse hits)))
