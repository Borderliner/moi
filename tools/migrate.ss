;; Plan edits in Chez character offsets. Only replace tokens or known
;; punctuation, so comments, strings and formatting survive migration.
(import (chezscheme))
(library-directories (cons "scheme" (library-directories)))
(import (only (moi private braces) group-patterns))
(include "scheme/moi/private/vocabulary.ss")
(define old? (equal? (car (command-line-arguments)) "--from-054"))
(define clauses? (or old? (equal? (car (command-line-arguments)) "--from-055")))
(define args (if clauses? (cdr (command-line-arguments)) (command-line-arguments)))
(define file (car args))
(define application? (string-ci=? (path-extension file) "moi"))
(define output (and (pair? (cdr args)) (cadr args)))
(define text (call-with-input-file file get-string-all))
(define (start a) (source-object-bfp (annotation-source a)))
(define (end a) (source-object-efp (annotation-source a)))
(define (raw a) (if (annotation? a) (annotation-stripped a) a))
(define (parts a) (annotation-expression a))
(define edits '())
(define prefixes '())
(define framework-prefixes '())
(define review? #f)
(define (report a fmt . values)
  (let-values ([(path line col) (locate-source-object-source (annotation-source a) #t #t)])
    (printf "~a:~a:~a  ~a~%" path line col (apply format fmt values))))
(define (review a message)
  (set! review? #t)
  (report a "REVIEW  ~a" message))
(define (replace i j s) (set! edits (cons (list i j s) edits)))
(define (edit a s)
  (report a "~a → ~a" (substring text (start a) (end a)) s)
  (replace (start a) (end a) s))
(define (remove-token a)
  (let ([i (end a)])
    (replace (start a) (if (and (< i (string-length text))
                                (char=? (string-ref text i) #\space)) (+ i 1) i) "")))
(define (prefix? s prefix)
  (and (>= (string-length s) (string-length prefix))
       (string=? prefix (substring s 0 (string-length prefix)))))
(define (path-name lib)
  (apply string-append (symbol->string (car lib))
    (map (lambda (part) (string-append "/" (symbol->string part))) (cdr lib))))
(define (simple-library? lib)
  (and (list? lib) (pair? lib) (for-all symbol? lib)
       (not (memq (car lib) '(only open except for prefix rename rnrs scheme library)))))
(define (target-library lib id libraries)
  (cond
    [(equal? lib '(moi views)) '(moi ui)]
    [(equal? lib '(moi container)) '(moi view)]
    [(equal? lib '(moi container tree)) '(moi view tree)]
    ;; Before moi/ui owned named properties, it hosted the view tree.
    [(and (equal? lib '(moi ui))
          (or (member '(moi views) libraries)
              (and (not (member '(moi container) libraries))
                   (not (member '(moi view) libraries))
                   (memq id '(host/ ui: ui::)))))
     '(moi view)]
    [else lib]))
(define (qualified spec lib id libraries)
  (let* ([target (target-library lib id libraries)]
         [leaf (symbol->string (car (reverse target)))]
         [s (symbol->string id)] [n (string-length s)]
         [suffix (cond [(and (>= n 2) (string=? (substring s (- n 2) n) "::")) 2]
                       [(and (> n 0) (memv (string-ref s (- n 1)) '(#\: #\/))) 1]
                       [else 0])])
    (when (member lib '((moi) (moi ui) (moi container) (moi view) (moi state) (moi model)))
      (set! framework-prefixes (cons s framework-prefixes)))
    (cond
      [(or (= suffix 0) (= suffix n))
       (review spec "choose a namespace ending in /") #f]
      [else
       (let* ([old (substring s 0 (- n suffix))]
              [alias (if (or (= (string-length old) 1)
                             (and (equal? target '(moi view)) (member old '("container" "host" "ui"))))
                         leaf old)]
              [new (string-append alias "/")])
         (unless (string=? s new)
           (set! prefixes (cons (cons s new) prefixes)))
         (string->symbol
           (if (string=? leaf alias) (path-name target)
               (string-append (path-name target) ":" alias))))])))
(define (header spec libraries)
  (let* ([s (raw spec)]
         [next
          (cond
            [(member s '((chezscheme) (moi syntax))) #f]
            [(and (list? s) (= (length s) 3) (eq? (car s) 'prefix)
                  (simple-library? (cadr s)) (symbol? (caddr s)))
             (qualified spec (cadr s) (caddr s) libraries)]
            [(and (list? s) (pair? s) (eq? (car s) 'only) (pair? (cdr s))
                  (simple-library? (cadr s)))
             (cons 'only (cons (string->symbol (path-name (target-library (cadr s) #f libraries))) (cddr s)))]
            [(simple-library? s)
             (list 'open (string->symbol (path-name (target-library s #f libraries))))]
            [else
             (unless application? (review spec "check selected or renamed imports and their bindings"))
             s])])
    (unless (equal? s next)
      (cond
        [(exists (lambda (c) (memv c '(#\; #\#)))
                 (string->list (substring text (start spec) (end spec))))
         (review spec "move the comments outside this import before converting")]
        [next (edit spec (format "~s" next))]
        [else (report spec "remove implicit ~s" s) (remove-token spec)]))
    next))
(define (imports a)
  (let* ([libraries (map (lambda (s)
                           (if (and (pair? s) (eq? (car s) 'prefix) (pair? (cdr s))) (cadr s) s))
                         (cdr (raw a)))]
         [new (map (lambda (spec) (header spec libraries)) (cdr (parts a)))])
    (guard (e [(message-condition? e)
               (review a (apply format (condition-message e) (condition-irritants e)))])
      (application-imports file (filter values new)))))
(define (renamed id)
  (let* ([s (symbol->string id)]
         [entry (find (lambda (p) (prefix? s (car p))) prefixes)])
    (and entry (string-append (cdr entry) (substring s (string-length (car entry)) (string-length s))))))
(define (canonical id)
  (let* ([s (and (symbol? id) (symbol->string id))]
         [prefix (and s (find (lambda (p) (prefix? s p)) framework-prefixes))])
    (if prefix (string->symbol (substring s (string-length prefix) (string-length s))) id)))
(define (name a)
  (let* ([id (raw a)] [s (symbol->string id)] [new (renamed id)])
    (cond
      [(or (memv #\. (string->list s)) (prefix? s ":"))
       (review a "rename this identifier to distinguish it from a field or keyword")]
      [(memq id '(define define-record-type lambda case-lambda define-model define-component event-case))
       (review a "reserved application spelling used as a binding or value")]
      [new (replace (start a) (end a) new)])))
;; Work with the top-level parts of a clause. Nested calls, quoted data
;; and comments can all contain the same words as our markers.
(define (convert-clauses arms event?)
  (define (arm a)
    (let* ([xs (parts a)] [pat (car xs)] [first (cadr xs)]
           [fallback? (eq? (raw pat) 'else)]
           [guard? (and (not fallback?) (member (raw first) '(:when (quote when))))])
      (unless (or (and event? (eq? (raw pat) 'on))
                  (and (not event?) (or (eq? (raw first) '=>)
                                         (and (eq? (raw first) 'when) (>= (length xs) 4)
                                              (eq? (raw (cadddr xs)) '=>))))
                  (and fallback? (eq? (raw first) '=>)))
        (cond
          [(or (and guard? (< (length xs) 4))
               (and event? (not fallback?) (not (pair? (raw pat)))))
           (review a "check the event pattern and guard before migrating")]
          [else
           (report a "separate pattern and result with =>")
           (when event?
             (replace (start a) (+ 1 (start a)) (if fallback? "(" "(on "))
             (replace (- (end a) 1) (end a) ")"))
           (when guard? (edit first "when"))
           (let ([i (start (if guard? (cadddr xs) first))])
             (replace i i (if (char-whitespace? (string-ref text (- i 1))) "=> " " => ")))]))))
  (when (and (pair? arms)
             (for-all (lambda (a) (and (list? (raw a)) (>= (length (raw a)) 2))) arms)
             (eq? 'else (car (raw (car (last-pair arms)))))) (for-each arm arms)))
(define (named head signature body)
  (let* ([params (parts signature)] [id (car params)]
         [event (and (= (length body) 1) (list? (raw (car body)))
                     (pair? (raw (car body))) (parts (car body)))]
         [handler? (and event (eq? 'event-case (canonical (raw (car event))))
                        (>= (length event) 3) (= (length params) 3)
                        (eq? (raw (cadr event)) (raw (caddr params))))])
    (edit head (cond [(eq? 'define-component (canonical (raw head))) "defview"]
                     [handler? "defevent"] [else "defn"]))
    (replace (start signature) (+ 1 (start signature)) "")
    (replace (end id) (if (char=? #\space (string-ref text (end id))) (+ (end id) 1) (end id)) " [")
    (replace (- (end signature) 1) (end signature) "]")
    (for-each walk params)
    (if handler?
        (begin
          (let ([first (start (caddr event))])
            (if (exists (lambda (c) (memv c '(#\; #\#)))
                        (string->list (substring text (end signature) first)))
                (begin
                  (replace (start (car body)) (+ 1 (start (car body))) "")
                  (remove-token (car event))
                  (remove-token (cadr event)))
                (replace (start (car body)) first "")))
          (replace (- (end (car body)) 1) (end (car body)) "")
          (convert-clauses (cddr event) #t)
          (for-each walk (cddr event)))
        (for-each walk body))))
(define (pattern specs)
  (for-each
    (lambda (spec)
      (when (and (list? (raw spec)) (= (length (raw spec)) 2))
        (let ([key (car (parts spec))])
          (replace (end key) (end key) " as")
          (report key "name the target with as")))
      (walk spec))
    specs))
(define (model a h xs)
  ;; Existing exports, imported aliases and procedure-valued uses of
  ;; make-X can all survive, including in files outside this project.
  (let* ([type (raw (cadr xs))] [i (end a)]
         [indent (make-string (sub1 (source-column a)) #\space)])
    (edit h "defstruct")
    (replace i i (format "\n~a(defn make-~a [] (~a-new))" indent type type))))
(define (source-column a)
  (let-values ([(path line col) (locate-source-object-source (annotation-source a) #t #t)]) col))
(define (walk a)
  (let ([x (raw a)])
    (cond
      [(symbol? x) (name a)]
      [(pair? x)
       (let* ([xs (parts a)] [h (car xs)] [tag (canonical (raw h))])
         (cond
           [(eq? tag 'quote) (void)]
           [(not (list? x)) (review a "convert dotted parameters to & rest or keep this library in Scheme")]
           [(memq tag '(quasiquote syntax quasisyntax define-syntax define-record-type module alias include))
            (review a (format "check ~a manually or keep it in a Scheme library" tag))]
           [(and (eq? tag 'import) (pair? (cdr xs)))
            (imports a)]
           [(and (eq? tag 'library) (>= (length xs) 4) (pair? (cadr x)))
            (for-each walk (cdddr xs))]
           [(memq tag '(define define-component))
            (cond
              [(and (>= (length x) 3) (pair? (cadr x)) (list? (cadr x)) (symbol? (caadr x)))
               (named h (cadr xs) (cddr xs))]
              [(and (= (length x) 3) (eq? tag 'define) (symbol? (cadr x)))
               (edit h "def") (for-each walk (cdr xs))]
              [else (review a "convert this definition manually")])]
           [(and (eq? tag 'defevent) (>= (length xs) 4))
            (convert-clauses (cdddr xs) #t) (for-each walk xs)]
           [(and (eq? tag 'match) (>= (length xs) 3))
            (convert-clauses (cddr xs) #f) (for-each walk xs)]
           [(eq? tag 'event-case) (review h "lift this match into a two-argument defevent")]
           [(eq? tag 'define-model)
            (model a h xs)
            (for-each walk (cddr xs))]
           [(memq tag '(lambda case-lambda))
            (if (and (eq? tag 'lambda) (or (null? (cdr x)) (not (list? (cadr x)))))
                (review h "use fn with & rest")
                (begin
                  (edit h (if (eq? tag 'lambda) "fn" "fn case"))
                  (for-each walk (cdr xs))))]
           [(and (eq? tag 'fields) (>= (length xs) 3))
            (walk (cadr xs)) (pattern (cddr xs))]
           [else (for-each walk xs)]))])))
(define forms
  (let* ([b (open-file-input-port file)] [sfd (make-source-file-descriptor file b #t)]
         [p (transcoded-port b (current-transcoder))])
    (let loop ([fp 0] [items '()])
      (let-values ([(x next) (get-datum/annotations p sfd fp)])
        (if (eof-object? x)
            (begin (close-port p) (reverse items))
            (loop next (cons (if application? (group-patterns x) x) items)))))))
(unless (and (pair? forms) (pair? (raw (car forms))) (memq (car (raw (car forms))) '(library import)))
  (printf "~a:1:1  REVIEW  add an explicit import header~%" file) (exit 2))
;; [x y] can be either an old field list or one defaulted field. Only
;; rewrite record declarations when the caller identifies the old grammar.
(define (legacy-record a)
  (let* ([xs (parts a)] [h (car xs)] [x (raw a)])
    (case (car x)
      [(defmodel) (when (>= (length xs) 2) (model a h xs))]
      [(defstruct)
       (if (and (= (length x) 3) (list? (caddr x)) (for-all symbol? (caddr x)))
           (let ([fields (caddr xs)])
             (report fields "remove the positional field wrapper")
             (replace (start fields) (+ 1 (start fields)) "")
             (replace (- (end fields) 1) (end fields) ""))
           (review a "expected a pre-0.55 positional declaration"))]
      [(fields)
       (when (>= (length xs) 3)
         (replace (start a) (+ 1 (start a)) "{")
         (remove-token h)
         (replace (- (end a) 1) (end a) "}"))])))
(define (references a depth)
  (let ([x (raw a)])
    (cond
      [(and (symbol? x) (= depth 0))
       (let ([new (renamed x)]) (when new (replace (start a) (end a) new)))]
      [(pair? x)
       (cond
         [(and (= depth 0) (memq (car x) '(quote syntax))) (void)]
         [(not (list? x)) (review a "check references in dotted data")]
         [else
          (when (and clauses? (zero? depth))
            (when old? (legacy-record a))
            (case (car x)
              [(defevent) (when (>= (length x) 4) (convert-clauses (cdddr (parts a)) #t))]
              [(match) (when (>= (length x) 3) (convert-clauses (cddr (parts a)) #f))]))
          (let ([next (case (car x)
                        [(quasiquote) (+ depth 1)]
                        [(unquote unquote-splicing) (max 0 (- depth 1))]
                        [else depth])])
            (for-each (lambda (item) (references item next)) (parts a)))])])))
(define (migrate-application)
  (let* ([first (car forms)] [library? (eq? (car (raw first)) 'library)]
         [program (if library? (cdddr (parts first)) forms)])
    (unless (and (pair? program) (pair? (raw (car program))) (eq? (car (raw (car program))) 'import))
      (review first "expected an import header") (exit 2))
    (imports (car program))
    (when (or clauses? (pair? prefixes))
      (when library? (references (caddr (parts first)) 0))
      (for-each (lambda (item) (references item 0)) (cdr program)))))
(if application? (migrate-application) (for-each walk forms))
(when review? (exit 2))
(define (before? x y)
  ;; In (define (f) ...), insert the opening [ before replacing the
  ;; closing parenthesis at that same offset.
  (or (< (car x) (car y))
      (and (= (car x) (car y)) (< (cadr x) (cadr y)))))
(when output
  (call-with-output-file output
    (lambda (p)
      (let loop ([from 0] [todo (list-sort before? edits)])
        (if (null? todo)
            (display (substring text from (string-length text)) p)
            (let ([change (car todo)])
              (display (substring text from (car change)) p)
              (display (caddr change) p)
              (loop (cadr change) (cdr todo))))))))
