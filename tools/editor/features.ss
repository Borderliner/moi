;; While a user is typing, recover the containing forms for navigation.
;; Only the unmodified buffer feeds diagnostics or formatting.
(define (repair b)
  (define s (buffer-text b))
  (define n (string-length s))
  (if (null? (buffer-errors b)) b
      (let loop ([i 0] [stack '()] [mode 'plain])
        (if (>= i n)
            ;; An unfinished string late in a library otherwise hides every
            ;; earlier declaration in that library from hover and navigation.
            (if (and (null? stack) (not (eq? mode 'string))) b
                (let* ([close (if (eq? mode 'string) (if (> i n) "\\\"" "\"") "")]
                       [tail (string-append close "\n" (list->string stack))]
                       [copy (read-buffer (buffer-path b) (string-append s tail))])
                  (make-buffer (buffer-path b) s (buffer-forms copy) (buffer-errors b))))
            (let ([c (string-ref s i)])
              (cond
                [(eq? mode 'comment) (loop (+ i 1) stack (if (char=? c #\newline) 'plain mode))]
                [(char=? c #\\) (loop (+ i 2) stack mode)]
                [(char=? c #\") (loop (+ i 1) stack (if (eq? mode 'plain) 'string 'plain))]
                [(eq? mode 'string) (loop (+ i 1) stack mode)]
                [(char=? c #\;) (loop (+ i 1) stack 'comment)]
                [(memv c '(#\( #\[ #\{))
                 (loop (+ i 1) (cons (case c [(#\() #\)] [(#\[) #\]] [else #\}]) stack) mode)]
                [(and (pair? stack) (char=? c (car stack))) (loop (+ i 1) (cdr stack) mode)]
                [else (loop (+ i 1) stack mode)]))))))

(define (token-bounds b pos)
  (define s (buffer-text b))
  (define (part? i)
    (and (<= 0 i) (< i (string-length s))
         (let ([c (string-ref s i)])
           (not (or (char-whitespace? c) (memv c '(#\( #\) #\[ #\] #\{ #\} #\" #\; #\' #\, #\x60)))))))
  (cons (let loop ([i pos]) (if (part? (- i 1)) (loop (- i 1)) i))
        (let loop ([i pos]) (if (part? i) (loop (+ i 1)) i))))
(define (word b pos)
  (let* ([p (token-bounds b pos)] [s (buffer-text b)])
    (let loop ([i pos])
      (if (or (= i (cdr p)) (char=? (string-ref s i) #\.))
          (substring s (car p) i) (loop (+ i 1))))))
;; Only classify the markers in their grammatical positions. In a guard
;; or result, the same words can be ordinary user bindings or Scheme forms.
(define (clause-marker forms)
  (let* ([token (nth forms 0)] [arm (nth forms 1)] [outer (nth forms 2)]
         [kind (clause-kind outer arm)] [xs (children arm)]
         [guard (guard-marker kind xs)])
    (and kind token
         (cond [(and (memq kind '(on fallback)) (eq? token (car xs))) (raw token)]
               [(eq? token guard) 'when]
               [(eq? token (result-marker kind xs guard)) '=>]
               [else #f]))))
(define (marker-help marker)
  (case marker
    [(on) (list "(on (tag payload ...) when test => result)"
            "Match an event by its literal tag. Payload names are available in the optional guard and the result.\n\n**Example**  `(on (add n) => (+ count n))`")]
    [(when) (list "when test => result"
              "Evaluate the guard once after the pattern matches. A false result tries the next clause.\n\n**Example**  `[(:ok n) when (positive? n) => n]`")]
    [(=>) (list "=> expression ..."
            "Start the result of a matching clause. Expressions run in order. The last expression supplies the return values, including effects.\n\n**Example**  `(on (reset) => 0)`")]
    [(else) (list "else => fallback"
              "Required final clause. Runs when all earlier patterns or guards fail.\n\n**Example**  `(else => model)`")]))

(define (marker-options forms)
  (let* ([token (nth forms 0)] [arm (nth forms 1)] [outer (nth forms 2)]
         [kind (clause-kind outer arm)] [xs (children arm)]
         [index (if (eq? kind 'on) 2 1)])
    (cond
      [(not (id token)) '()]
      [(and (eq? (head outer) 'defevent) (eq? token (nth xs 0))
            (>= (length (children outer)) 4) (memq arm (cdddr (children outer))))
       '(on else)]
      [(not kind) '()]
      [(eq? token (nth xs index)) (if (eq? kind 'fallback) '(=>) '(when =>))]
      [(and (guard-marker kind xs) (eq? token (nth xs (+ index 2)))) '(=>)]
      [else '()])))

(define (target b pos)
  (let* ([path (ancestors b pos)] [xs (at-bindings b pos)]
         [name (word b pos)] [read? (cell-read? b name)])
    (and (not (clause-marker path))
         (or (field-entry (field-context xs path) name)
             (resolve xs (read-name name read?) read?)
             (find (lambda (d) (memq (decl-token d) path)) (map cdr xs))))))
(include "tools/editor/help.ss")
(define (source-target b pos)
  (let* ([forms (ancestors b pos)]
         [d (help-binding b #f forms (lambda () (target b pos)))])
    (and d (decl-source d) d)))
(define (definition-at b pos)
  (let ([lib (imported-library b (ancestors b pos))])
    (if lib
        (let ([name (nth (children (library-form lib)) 1)])
          (location lib (start name) (end name)))
        (let ([d (source-target b pos)]) (if d (decl-location d) 'null)))))
(define (help-binding b form forms fallback)
  (let ([tag (head form)] [header (imports b)])
    (cond
      [(and (memq tag header-words) (memq tag (header-options b form)))
       (header-binding b form tag)]
      ;; Library names and namespace fragments may look like procedures.
      [(and (eq? (head header) 'import) (memq header forms))
       (let* ([token (nth forms 0)] [parent (nth forms 1)] [outer (nth forms 2)]
              [selector (cond [(memq (head parent) '(only except)) parent]
                              [(eq? (head outer) 'rename) outer]
                              [else #f])])
         (and (id token) selector (memq (head selector) (header-options b selector))
              (lookup (import-set (project-root b)
                        (let ([spec (raw (nth (children selector) 1))])
                          (if (symbol? spec)
                              (guard (e [else '()])
                                (car (application-imports "import" (list (list 'open spec)))))
                              spec)))
                      (if (eq? selector outer) (id (nth (children parent) 0)) (id token)))))]
      [(and (library-form b) (memq (nth (children (library-form b)) 1) forms)) #f]
      [else (fallback)])))
;; Triple-semicolon comments document declarations without changing the
;; executable form. Read only the contiguous block above this definition.
(define (doc-comment d)
  (define text (buffer-text (decl-source d)))
  (define (line-start i)
    (if (or (zero? i) (char=? (string-ref text (- i 1)) #\newline))
        i (line-start (- i 1))))
  (define (skip i limit)
    (if (and (< i limit) (char-whitespace? (string-ref text i)))
        (skip (+ i 1) limit) i))
  (let* ([at (start (decl-form d))] [line (line-start at)])
    (and (= at (skip line at))
         (let loop ([line line] [lines '()])
           (define (finish) (and (pair? lines) (join lines "\n")))
           (if (zero? line) (finish)
               (let* ([lf (- line 1)] [before (line-start lf)]
                      [end (if (and (> lf before) (char=? (string-ref text (- lf 1)) #\return))
                               (- lf 1) lf)]
                      [i (skip before end)])
                 (if (and (<= (+ i 3) end) (string=? ";;;" (substring text i (+ i 3))))
                     (loop before (cons (substring text (skip (+ i 3) end) end) lines))
                     (finish))))))))
(define (docstring d)
  (let* ([f (decl-form d)] [xs (children f)] [s (raw (nth xs 2))]
         [v (decl-value d)] [inner (raw (nth (children v) 1))])
    (cond
      [(and (string? s) (memq (head f) '(def defn defsignal defcomputed defmemo define)) (>= (length xs) 4)) s]
      [(and (eq? (head v) 'fn) (string? inner)) inner]
      [(and f (decl-source d) (doc-comment d)) => values]
      [(eq? (head f) 'defview) "Returns a UI element."]
      [(eq? (head f) 'defmemo) "Returns a memoized view. Arguments and tracked reads determine when its builder runs."]
      [(eq? (head f) 'defsignal) "Writable signal. Read with `@name` in .moi or `reactive/get`. Update with `reactive/set-value!` or `reactive/update!`."]
      [(eq? (head f) 'defcomputed) "Read-only computed cell. Read with `@name` in .moi or `reactive/get` to track the derived value."]
      [(eq? (head f) 'defevent) "Handles a message and returns the next model, optionally with effects."]
      [else ""])))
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
    [(memq (head f) '(defn defevent defview defmemo)) (params (cddr xs))]
    [(type? d) (list (map raw (decl-fields d)))]
    [(and (pair? (raw name)) (memq (head f) '(define define-control define-painter define-component)))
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
;; Inherit help through declarations such as (def at view/at), even when
;; re-exported. Keep the actual alias for navigation and references.
(define (help-origin d)
  (let loop ([current d] [seen '()])
    (let ([value (id (decl-value current))])
      (if (or (not value) (guide-for current)
              (not (memq (head (decl-form current)) '(def define))))
          current
          (let* ([scope (at-bindings (decl-source current) (start (decl-value current)))]
                 [next (lookup scope value)])
            (if (or (not next) (exists (lambda (d) (same-decl? d next)) seen)) current
                (loop next (cons current seen))))))))
(define (parameters d)
  (define (names args)
    (cond [(null? args) '()]
          [(and (eq? (car args) '&) (pair? (cdr args)))
           (list (format "~s ..." (cadr args)))]
          [else (cons (format "~s" (car args)) (names (cdr args)))]))
  (let* ([source (help-origin d)] [g (guide-for source)])
    (or (and g (guide-shapes g)) (map names (arglists source)))))
(define (label name args) (string-append "(" (join (cons name args) " ") ")"))
(define (detail name d)
  (let ([params (parameters d)])
    (if (pair? params) (join (map (lambda (args) (label name args)) params) "\n")
        name)))
(define (documentation name binding)
  (define d (help-origin binding))
  (define g (guide-for d))
  (define tag (view-form d))
  (define options (view-options tag))
  (cond
    [(and (not (eq? d binding)) (not (equal? "" (docstring binding)))) (docstring binding)]
    [(not g) (docstring d)]
    [else
      (string-append (guide-summary g)
        (if (null? options) ""
            (string-append "\n\n**Optional" (if (memq tag '(row column)) " in `options`" " properties") "**  "
              (join (map (lambda (key) (format "`~a`" key)) options) ", ")))
        (case (decl-original d)
          [(def defn defevent defview defstruct defsignal defcomputed defmemo define-component define-model
            define define-record-type define-syntax) "\n\n**Defines**  "]
          [(import export library import-library export-rename open only except prefix rename for)
           (if (decl-source d) "\n\n**Returns**  " "\n\n**Effect**  ")]
          [else "\n\n**Returns**  "])
        (guide-result g)
        "\n\n**Example**\n\n```scheme\n" (example-text name (guide-example g)) "\n```")]))
(define (markdown text) (obj "kind" "markdown" "value" text))
(define (variadic? params)
  (and (pair? params)
       (let* ([last (car (last-pair params))] [n (string-length last)])
         (and (>= n 3) (equal? (substring last (- n 3) n) "...")))))
(define (signatures b pos)
  (let* ([forms (ancestors b pos)]
         [call (find (lambda (a) (and (symbol? (head a)) (< (start a) pos (end a)))) forms)]
         [name (and call (symbol->string (head call)))]
         [d (and name (not (exists literal? forms))
                 (help-binding b call forms (lambda () (lookup (at-bindings b pos) name))))]
         [args (if d (parameters d) '())])
    (if (null? args) 'null
        (let* ([n (length (filter (lambda (a) (< (end a) pos)) (cdr (children call))))]
               [active (let loop ([xs args] [i 0])
                         (cond [(or (null? (cdr xs)) (< n (length (car xs))) (variadic? (car xs))) i]
                               [else (loop (cdr xs) (+ i 1))]))]
               [doc (markdown (documentation name d))])
          (obj "signatures"
               (list->vector
                 (map (lambda (params)
                        (obj "label" (label name params) "documentation" doc
                             "parameters" (list->vector
                                            (map (lambda (x) (obj "label" x)) params))))
                      args))
               "activeSignature" active
               "activeParameter" (max 0 (min n (- (length (list-ref args active)) 1))))))))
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
;; Keywords inside a clause belong to its enclosing macro. The same
;; spelling in a plain application must still resolve like any other call.
(define (extension-clauses b forms)
  (let* ([empty? (and (pair? forms) (null? (raw (car forms))))]
         [stack (if empty? forms (if (pair? forms) (cdr forms) '()))]
         [header (nth stack 0)] [arm (nth stack 1)] [call (nth stack 2)]
         [rule (and call (or empty? (eq? (car forms) (nth (children header) 0)))
                    (eq? header (nth (children arm) 0)) (memq arm (children call))
                    (extension-rule b call))])
    (and rule (json:ref rule "clauses"))))
(define (clause-label name spec)
  (label name
    (map (lambda (i) (if (= i (json:ref spec "bind" 0)) "name" (format "arg~a" i)))
         (cdr (iota (+ 1 (json:ref spec "arguments")))))))
(define (clause-description spec)
  (string-append "Follow the header with one or more expressions."
                 (if (positive? (json:ref spec "bind" 0)) " The name is local to this clause." "")
                 (if (json:ref spec "last" #f) " This clause must come last." "")))
(define (hover b offset)
  ;; Treat the opening parenthesis of a call as part of the hover target.
  ;; The reader supplies the head so strings, comments and data stay inert.
  (define path (ancestors b offset))
  (define inner (nth path 0))
  (define op
    (and inner (= offset (start inner)) (symbol? (head inner))
         (char=? (string-ref (buffer-text b) offset) #\()
         (car (children inner))))
  (define pos (if op (start op) offset))
  (define name (word b pos))
  (define forms (if op (cons op path) path))
  (define form (nth forms 1))
  (define operator? (and form (eq? (car forms) (nth (children form) 0))))
  (define (show signature body)
    ;; Keep a slash-qualified name together even in clients whose word
    ;; boundaries split it. Dotted field paths have separate hover targets.
    (let ([contents (markdown (string-append "```scheme\n" signature "\n```\n\n" body))]
          [token (car forms)])
      (if (memv #\. (string->list (id token)))
          (obj "contents" contents)
          (obj "contents" contents "range" (span b (min offset (start token)) (end token))))))
  (cond
    [(or (not (id (nth forms 0)))
         (exists literal? (if operator? (cddr forms) forms))) 'null]
    [(let ([clauses (extension-clauses b forms)]) (and clauses (json:ref clauses name)))
     => (lambda (spec) (show (clause-label name spec) (clause-description spec)))]
    [(clause-marker forms)
     => (lambda (marker)
          (apply show (marker-help marker)))]
    [(imported-library b forms)
     => (lambda (lib)
          (let* ([header (children (library-form lib))]
                 [entries (exports-for (project-root b) (buffer-path lib))]
                 [count (length entries)])
            (show (format "(library ~s)" (raw (nth header 1)))
              (string-append
                (format "**~a export~a**  " count (if (= count 1) "" "s"))
                (join (map (lambda (p) (format "`~a`" (car p)))
                           (list-head entries (min count 8))) ", ")
                (if (> count 8) ", …" "")
                "\n\nUse **Go to Definition** to open the module."))))]
    [(property-at b forms)
     => (lambda (info)
          (show (label name (list (car info)))
            (string-append (cadr info) "\n\n**Example**\n\n```scheme\n" (caddr info) "\n```")))]
    [(help-binding b (and operator? form) forms (lambda () (target b pos)))
     => (lambda (d) (show (detail name d) (documentation name d)))]
    [else 'null]))
(define (completions b pos)
  (define bounds (token-bounds b pos))
  (define fragment (substring (buffer-text b) (car bounds) pos))
  (define read? (cell-read? b fragment))
  (define parts (reverse (split-dots (read-name fragment read?))))
  (define prefix (car parts))
  (define forms (ancestors b pos))
  (define form (nth forms 1))
  (define headers
    (if (and form (eq? (car forms) (nth (children form) 0)))
        (header-options b form) '()))
  (define xs (at-bindings b pos))
  (define type (or (field-context xs forms)
                   (and (pair? (cdr parts)) (receiver xs (reverse (cdr parts)) #t read?))))
  (define seen (make-hashtable string-hash string=?))
  (define range (span b (- pos (string-length prefix)) (cdr bounds)))
  (define (item name kind info doc)
    (and (starts? name prefix) (not (hashtable-contains? seen name))
         (begin
           (hashtable-set! seen name #t)
           (obj "label" name "kind" kind "detail" info "documentation" doc
                "textEdit" (obj "range" range "newText" name)))))
  (cond
    [(exists literal? forms) '#()]
    [(extension-clauses b forms)
     => (lambda (clauses)
          (list->vector
            (filter-map (lambda (p)
                          (item (car p) 14 (clause-label (car p) (cdr p))
                                (markdown (clause-description (cdr p)))))
                        (json:members clauses))))]
    [(pair? (marker-options forms))
     (list->vector
       (filter-map (lambda (marker)
                     (let ([info (marker-help marker)])
                       (item (symbol->string marker) 14 (car info) (markdown (cadr info)))))
                   (marker-options forms)))]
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
                  (item name (cond [(type? d) 22] [(pair? (parameters d)) 3] [else 6])
                        (detail name d) (markdown (documentation name d))))))
         (append (map (lambda (k) (cons (symbol->string k) (header-binding b form k))) headers)
                 xs)))]))

(define (same-decl? d other)
  (and d other (decl-source d) (decl-source other) (equal? (origin d) (origin other))
       (= (start (decl-token d)) (start (decl-token other)))))
(define (references b pos include?)
  (define d (source-target b pos))
  (define hits (if (and d include?) (list (decl-location d)) '()))
  (define (search buf)
    (define xs (bindings buf))
    (define names (map car (filter (lambda (p) (same-decl? d (cdr p))) xs)))
    (define key (id (decl-token d)))
    (walk-identifiers buf
      (lambda (a stack)
        (let* ([read? (cell-read? buf (id a))] [name (read-name (id a) read?)]
               [parts (reverse (split-dots name))])
          (when (and (not (and (eq? buf (decl-source d)) (= (start a) (start (decl-token d)))))
                     (or (member name names) (member key parts) (member (car (reverse parts)) names)))
            (let ([scope (append (locals buf stack (start a)) xs)])
              (let loop ([path (reverse parts)] [text ""] [at (+ (start a) (if read? 1 0))])
                (when (pair? path)
                  (let* ([part (car path)] [here (string-append text part)] [to (+ at (string-length part))])
                    (when (same-decl? d (resolve scope here read?))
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
