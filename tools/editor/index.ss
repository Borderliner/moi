;; The index stores declarations, not just spellings. Prefixes and renames
;; change the visible key, retaining the original buffer and source range.
(define sdk-root (slashes (current-directory)))
(define scheme-root (path+ sdk-root "scheme"))
(define opened (make-hashtable string-hash string=?))
(define files (make-hashtable string-hash string=?))
(define namespaces (make-eq-hashtable))
(define extensions (make-eq-hashtable))
(define public (make-hashtable string-hash string=?))
(define (reset-index!)
  (hashtable-clear! namespaces)
  (hashtable-clear! extensions)
  (hashtable-clear! public))
(define (get-buffer path)
  (or (hashtable-ref opened path #f)
      (hashtable-ref files path #f)
      (and (file-regular? path)
           (let ([b (read-buffer path (source-text path))])
             (hashtable-set! files path b)
             b))))
(define (project-root b)
  (define path (buffer-path b))
  (define lib (library-form b))
  (define dir (path-parent path))
  (define name (and lib (raw (nth (children lib) 1))))
  (let loop ([d dir])
    (let ([parent (path-parent d)])
      (cond
        [(file-regular? (path+ d "moi.json")) d]
        [(or (equal? d parent) (equal? parent ""))
         (if (and (pair? name) (list? name))
             (fold-left (lambda (p _) (path-parent p)) dir (cdr name)) dir)]
        [else (loop parent)]))))
(define (safe-name? s)
  (and (string? s) (positive? (string-length s)) (not (member s '("." "..")))
       (for-all (lambda (c) (or (char-alphabetic? c) (char-numeric? c)
                                (memv c '(#\- #\_ #\. #\+)))) (string->list s))))
(define (editor-pin config key)
  (define (lookup o k) (and o (json:ref o k #f)))
  (define (pin o) (lookup (lookup o "dependencies") key))
  (let* ([flavors (lookup config "flavors")] [choice (getenv "MOI_EDITOR_FLAVOR")]
         [mode (if (equal? (getenv "MOI_EDITOR_MODE") "release") "release" "debug")]
         [f (and choice (lookup flavors choice))])
    (or (pin (lookup f mode)) (pin f) (pin config))))
(define (package-root root key)
  (guard (e [else #f])
    (let* ([manifest (path+ root "moi.json")]
           [pin (and (file-regular? manifest) (editor-pin (json:parse (source-text manifest)) key))]
           [v (and pin (json:ref pin "version"))]
           [sha (and pin (json:ref pin "sha256"))])
      (and pin (safe-name? v) (safe-name? sha)
           (join (list sdk-root "build/editor-packages" (string-downcase sha)) "/")))))
(define (module-path root name)
  (and (pair? name) (for-all symbol? name)
       (let* ([names (map symbol->string name)] [ns (car names)])
         (and (for-all safe-name? names)
              (let* ([base (cond [(equal? ns "moi") scheme-root]
                                 [(member ns '("rnrs" "chezscheme" "scheme")) #f]
                                 [else (or (package-root root ns) root)])]
                     [file (and base (path+ base (join names "/")))])
                (and file
                     (find (lambda (s) (or (hashtable-contains? opened s) (file-regular? s)))
                           (list (string-append file ".moi") (string-append file ".sls")))))))))

;; Keep the binding name separate from the source token. A generated
;; accessor such as node-direction points to the field named direction.
(define-record-type decl (fields source token form fields value original))
;; Core bindings have no file or source span. The reference registers
;; only documented exports of libraries already built into Chez.
(define chez-libraries (make-hashtable equal-hash equal?))
(define (core-decl name) (make-decl #f name #f #f #f name))
(define (chez-imports spec)
  (let ([key (if (and (list? spec) (pair? spec) (list? (car (last-pair spec))))
                 (list-head spec (- (length spec) 1)) spec)])
    (hashtable-ref chez-libraries key '())))
(define (type? d) (and d (decl-fields d)))
(define (type-fields f)
  (let ([xs (children f)])
    (case (head f)
      [(defstruct) (filter-map (lambda (a) (if (id a) a (nth (children a) 0))) (cddr xs))]
      [(define-model) (filter-map (lambda (a) (nth (children a) 0)) (cddr xs))]
      [(define-record-type)
       (let ([fields (find (lambda (a) (eq? (head a) 'fields)) (cddr xs))])
         (and fields (map (lambda (a) (if (id a) a (nth (children a) 1))) (cdr (children fields)))))]
      [else #f])))
(define (definition b a)
  (and (memq (head a) '(def defn defstruct defview defevent defsignal defcomputed defmemo define
                       define-component define-control define-painter define-syntax define-model define-record-type))
       (let* ([xs (children a)] [target (nth xs 1)]
              ;; A dotted rest parameter makes the signature an improper
              ;; list. Preserve the annotated head for navigation.
              [name (cond [(id target) target]
                          [(and (annotation? target) (pair? (annotation-expression target)))
                           (car (annotation-expression target))]
                          [else #f])])
         (and (id name)
              (make-decl b name a (type-fields a)
                (and (memq (head a) '(def define define-control)) (id target)
                     (pair? (cddr xs)) (car (last-pair xs)))
                (raw name))))))
(define (declaration-bindings b forms)
  (apply append
    (map (lambda (d)
           (let* ([key (id (decl-token d))]
                  [plain (list (cons key d))])
             ;; Generated bindings share the source declaration but have
             ;; different call shapes. Preserve their names across renames.
             (define (generated name token fields)
               (cons name (make-decl b token (decl-form d) fields #f (string->symbol name))))
             (if (not (type? d)) plain
                 (append plain
                   (case (head (decl-form d))
                     [(define-record-type)
                      (let* ([type (nth (children (decl-form d)) 1)]
                             [name (if (id type) (string-append "make-" key)
                                       (id (nth (children type) 1)))])
                        (if name (list (cons name d)) '()))]
                     [else
                      (cons (generated (string-append key "?") (decl-token d) #f)
                        (list (generated (if (eq? (head (decl-form d)) 'defstruct)
                                             (string-append key "-new") (string-append "make-" key))
                                  (decl-token d) (decl-fields d))
                              (generated (string-append key "-update") (decl-token d) (decl-fields d))))])
                   (filter-map
                     (lambda (field)
                       (and (id field)
                            (let ([name (string-append key "-" (id field))])
                              (generated name field #f))))
                     (decl-fields d))))))
         (filter-map (lambda (a) (definition b a)) forms))))
(define (own-bindings b) (declaration-bindings b (body b)))

(define (rename-bindings bindings pairs)
  (map (lambda (p)
         (let ([x (assq (string->symbol (car p)) pairs)])
           (if x (cons (symbol->string (cadr x)) (cdr p)) p)))
       bindings))
(define (import-set root spec)
  (define (inner) (import-set root (cadr spec)))
  (guard (e [else '()])
    (case (car spec)
      [(for library) (inner)]
      [(chezscheme scheme rnrs) (chez-imports spec)]
      [(prefix)
       (map (lambda (p) (cons (string-append (symbol->string (caddr spec)) (car p)) (cdr p)))
            (inner))]
      [(only except)
       (let ([names (map symbol->string (cddr spec))])
         (filter (lambda (p) (if (eq? 'only (car spec))
                                 (member (car p) names) (not (member (car p) names))))
                 (inner)))]
      [(rename) (rename-bindings (inner) (cddr spec))]
      [else
       (let ([file (module-path root spec)])
         (if file (exports-for root file) '()))])))
(define (lower-import b spec)
  (if (equal? "moi" (path-extension (buffer-path b)))
      (car (application-imports "import" (list spec))) spec))
(define (import-bindings b root)
  (define (resolve-set spec)
    ;; An incomplete entry must not hide the rest of the file's bindings.
    (guard (e [else '()])
      (import-set root (lower-import b spec))))
  (let ([specs (raw (imports b))])
    (if (and (list? specs) (pair? specs) (eq? (car specs) 'import))
        (apply append (map resolve-set (cdr specs))) '())))
(define (exports-for root path)
  (define key (string-append root "|" path))
  (or (hashtable-ref public key #f)
      (begin
        (hashtable-set! public key '()) ; break cycles during incomplete edits
        (let* ([b (get-buffer path)] [lib (library-form b)]
               [exports (children (nth (children lib) 2))]
               [own (own-bindings b)]
               [external (delay (import-bindings b root))]
               [result
                (let ()
                  (define (expose local visible)
                    (let ([entry (or (assoc (id local) own) (assoc (id local) (force external)))])
                      (cons (id visible) (if entry (cdr entry) (make-decl b local #f #f #f (raw local))))))
                  (apply append
                    (map (lambda (a)
                           (cond [(id a) (list (expose a a))]
                                 [(eq? 'rename (head a))
                                  (filter-map
                                    (lambda (pair)
                                      (let ([p (children pair)])
                                        (and (= 2 (length p)) (id (car p)) (id (cadr p))
                                             (expose (car p) (cadr p)))))
                                    (cdr (children a)))]
                                 [else '()]))
                         (if (pair? exports) (cdr exports) '()))))])
          (hashtable-set! public key result)
          result))))

(define (bindings b)
  (or (hashtable-ref namespaces b #f)
      (let* ([root (project-root b)]
             [xs (append (own-bindings b) (import-bindings b root)
                         (if (equal? "moi" (path-extension (buffer-path b)))
                             (append (import-set root '(moi syntax))
                                     (import-set root (car application-prelude))) '()))])
        (hashtable-set! namespaces b xs)
        xs)))
(define (lookup xs name) (let ([p (and name (assoc name xs))]) (and p (cdr p))))
(define (inside? a i) (and (annotation? a) (<= (start a) i (end a))))
(define (ancestors b i)
  (let loop ([xs (buffer-forms b)] [acc '()])
    (let ([a (find (lambda (a) (inside? a i)) xs)])
      (if a (loop (children a) (cons a acc)) acc))))

;; Follow only the library operand of an import set. A selector, a prefix
;; and the names of a rename pair can all look like real module names.
(define (imported-library b forms)
  (define header (imports b))
  (define token (nth forms 0))
  (define (operand a)
    (and (memq a forms)
         (if (memq (head a) '(open only except rename prefix for library))
             (operand (nth (children a) 1))
             (or (eq? a token) (memq token (children a))))))
  (and (eq? (head header) 'import) (memq header forms) (id token)
       (let ([entry (find operand (cdr (children header)))])
         (and entry
              (guard (e [else #f])
                (let loop ([spec (lower-import b (raw entry))])
                  (if (memq (car spec) '(only except rename prefix for library))
                      (loop (cadr spec))
                      (let* ([file (module-path (project-root b) spec)]
                             [lib (and file (get-buffer file))])
                        (and lib (equal? spec (raw (nth (children (library-form lib)) 1))) lib)))))))))

(define (locals b forms pos)
  (define (local arg value)
    (and (id arg) (not (eq? (raw arg) '&)) (cons (id arg) (make-decl b arg #f #f value #f))))
  (define (pattern a)
    (let ([xs (children a)])
      (cond
        [(and (id a) (not (memq (raw a) '(_ & else))) (not (starts? (id a) ":")))
         (list (local a #f))]
        [(or (memq (head a) '(list vector))
             (and (pair? xs) (id (car xs)) (starts? (id (car xs)) ":")))
         (params (cdr xs))]
        [(and (eq? (head a) 'fields) (pair? (cdr xs)))
         (params (map (lambda (key) (if (id key) key (nth (children key) 2))) (cddr xs)))]
        [else '()])))
  (define (params xs) (apply append (map pattern xs)))
  (define (arm xs event?)
    (let* ([clause (find (lambda (a) (inside? a pos)) xs)]
           [pat (nth (children clause) (if event? 1 0))] [parts (children pat)])
      (if event? (if (pair? parts) (params (cdr parts)) '()) (pattern pat))))
  ;; Internal definitions are mutually visible throughout their own body,
  ;; including at the declaration itself. Never scan a parameter list,
  ;; initializer, sibling clause or arbitrary application for definitions.
  (define (internal xs header)
    (if (and header (> pos (end header)))
        (declaration-bindings b (cdr (memq header xs)))
        '()))
  (define (clause-locals xs)
    (let* ([clause (find (lambda (a) (inside? a pos)) xs)]
           [parts (children clause)] [args (nth parts 0)])
      (append (internal parts args) (params (children args)))))
  (fold-right
    (lambda (form outer)
      (append
           (let* ([xs (children form)] [tag (head form)]
                  [second (nth xs 1)] [third (nth xs 2)])
             (cond
               [(memq tag '(defn defevent defview defmemo fn lambda))
                (let* ([i (if (memq tag '(lambda fn)) 1 2)]
                       [p (if (string? (raw (nth xs i))) (nth xs (+ 1 i)) (nth xs i))])
                  (cond
                    [(eq? 'case (raw p)) (clause-locals (cdr (memq p xs)))]
                    [(eq? tag 'defevent) (append (arm (if p (cdr (memq p xs)) '()) #t) (params (children p)))]
                    [else (append (internal xs p) (params (children p)))]))]
               [(eq? tag 'test) (internal xs second)]
               [(eq? tag 'test-each)
                (let ([rows (nth xs 3)])
                  (if (and rows (> pos (end rows)))
                      (append (internal xs rows) (params (children third))) '()))]
               [(eq? tag 'with-fixture)
                (let ([binding (children second)])
                  (if (or (inside? (nth binding 2) pos) (and second (> pos (end second))))
                      (append (internal xs second) (pattern (nth binding 0))) '()))]
               [(eq? tag 'match) (arm (if second (cddr xs) '()) #f)]
               [(memq tag '(if-let when-let))
                (if (or (inside? third pos) (and (eq? tag 'when-let) second (> pos (end second))))
                    (pattern (nth (children second) 0)) '())]
               [(eq? tag 'case-lambda) (clause-locals (cdr xs))]
               [(memq tag '(define define-component define-control define-painter))
                (let ([args (children second)])
                  (if (pair? args) (append (internal xs second) (params (cdr args))) '()))]
               [(eq? tag 'bind)
                (append (internal xs second)
                  (apply append
                    (map (lambda (pair)
                           (if (> pos (end pair)) (pattern (nth (children pair) 0)) '()))
                         (reverse (children second)))))]
               [(memq tag '(let let* letrec letrec*))
                (let* ([named? (and (eq? tag 'let) (id second))]
                       [pairs (if named? third second)])
                  (append
                   (internal xs pairs)
                   (if (and named? (or (inside? second pos) (and pairs (> pos (end pairs)))))
                       (params (list second)) '())
                   (filter-map
                    (lambda (pair)
                      (let ([items (children pair)])
                        (and (or (memq tag '(letrec letrec*)) (> pos (end pairs)) (= pos (end pair))
                                 (and (eq? tag 'let*) (> pos (end pair)))
                                 (inside? (nth items 0) pos))
                             (local (nth items 0) (nth items 1)))))
                    (reverse (children pairs)))))]
               [(memq tag '(let-values let*-values))
                (apply append (internal xs second)
                  (map (lambda (pair)
                         (let ([names (nth (children pair) 0)])
                           (if (or (> pos (end second)) (inside? names pos)
                                   (and (eq? tag 'let*-values) (> pos (end pair))))
                               (params (children names)) '())))
                       (reverse (children second))))]
               [(and (symbol? tag) (extension-binding b tag outer))
                => (lambda (rule) (params (extension-locals rule xs pos)))]
               [(and (symbol? tag) (let* ([s (symbol->string tag)] [n (string-length s)])
                                     (and (>= n 4) (equal? "each" (substring s (- n 4) n)))))
                (params (list (nth (children second) 0)))]
               [else '()]))
           outer))
    '() forms))
(define (at-bindings b offset)
  (append (locals b (ancestors b offset) offset) (bindings b)))

(define (split-dots s)
  (let loop ([i 0] [a 0] [xs '()])
    (cond [(= i (string-length s)) (reverse (cons (substring s a i) xs))]
          [(char=? #\. (string-ref s i)) (loop (+ i 1) (+ i 1) (cons (substring s a i) xs))]
          [else (loop (+ i 1) a xs)])))
(define (field-entry type name)
  (and (type? type)
       (let ([key (find (lambda (a) (equal? (id a) name)) (decl-fields type))])
         (and key (make-decl (decl-source type) key (decl-form type) #f #f #f)))))
(define (inferred xs expr depth)
  (and (< depth 12) expr
       (let* ([call (children expr)]
              [d (lookup xs (id (if (pair? call) (car call) expr)))])
         (cond [(type? d) (cons d expr)]
               [(and d (decl-value d))
                (inferred (append xs (bindings (decl-source d))) (decl-value d) (+ 1 depth))]
               [else #f]))))
(define (cell-read? b name)
  (and (starts? name "@") (equal? (path-extension (buffer-path b)) "moi")))
(define (read-name name read?)
  (if read? (substring name 1 (string-length name)) name))
(define (receiver xs path suggest? read?)
  (let* ([name (car path)] [d (lookup xs name)]
         ;; A signal's initial value is a navigation hint. A later write
         ;; can replace it with a different type, so skip diagnostics.
         [value (and d (if read?
                           (and suggest? (memq (head (decl-form d)) '(defsignal defcomputed))
                                (car (last-pair (children (decl-form d)))))
                           (decl-value d)))]
         [direct (and value
                      (inferred (append xs (bindings (decl-source d))) value 0))]
         ;; A matching parameter name is a hint for completion and navigation
         ;; only. It never makes a missing field a compile-time error.
         [hint (and suggest? d (decl-source d) (not (decl-value d))
                    (find (lambda (p) (and (type? (cdr p)) (string-ci=? name (car p)))) xs))])
    (let loop ([known (or direct (and hint (cons (cdr hint) #f)))] [more (cdr path)])
      (and known
           (if (null? more) (car known)
               (let* ([type (car known)] [args (children (cdr known))]
                      [field (field-entry type (car more))])
                 (and field
                      (let* ([key (decl-token field)]
                             [index (- (length (decl-fields type)) (length (memq key (decl-fields type))))]
                             [value (if (eq? (decl-original type) (raw (decl-token type)))
                                        (nth args (+ 1 index))
                                        (let ([supplied (find (lambda (x) (eq? (raw key) (head x))) args)])
                                          (nth (children (or supplied
                                                  (find (lambda (x) (eq? key (nth (children x) 0)))
                                                    (cddr (children (decl-form type)))))) 1)))])
                        (loop (inferred (append xs (bindings (decl-source type))) value 0) (cdr more))))))))))
(define (resolve xs name read?)
  (or (lookup xs name)
      (let ([path (reverse (split-dots name))])
        (and (pair? (cdr path))
             (field-entry (receiver xs (reverse (cdr path)) #t read?) (car path))))))

(define (walk-identifiers b proc)
  (define (walk a stack)
    (when (annotation? a)
      (cond [(id a) (proc a stack)]
            [(not (literal? a))
             (for-each (lambda (item) (walk item (cons a stack))) (children a))])))
  (for-each (lambda (a) (walk a '())) (body b)))

(define (record-call bindings form)
  (let ([d (lookup bindings (id (nth (children form) 0)))])
    (and (type? d) (eq? (head (decl-form d)) 'defstruct)
         (let* ([base (id (decl-token d))] [name (symbol->string (decl-original d))])
           (cond [(equal? name (string-append base "-new")) (cons d 1)]
                 [(equal? name (string-append base "-update")) (cons d 2)]
                 [else #f])))))
(define (field-context xs forms)
  (let* ([token (nth forms 0)] [pair (nth forms 1)] [call (nth forms 2)]
         [owner (and (eq? token (nth (children pair) 0)) (record-call xs call))])
    (and owner (>= (length (children call)) (cdr owner)) (memq pair (list-tail (children call) (cdr owner))) (car owner))))
(define (field-issues b)
  (define result '())
  (define (issue a message)
    (set! result (cons (make-issue (start a) (end a) message) result)))
  (define (check-call name form owner)
    (let* ([d (car owner)] [skip (cdr owner)] [args (children form)] [seen '()])
      (when (>= (length args) skip)
        (for-each
          (lambda (pair)
            (let* ([xs (children pair)] [key (car xs)] [field (id key)])
              (cond [(not (field-entry d field)) (issue key "unknown record field")]
                    [(member field seen) (issue key "duplicate record field")])
              (set! seen (cons field seen))))
          (filter (lambda (pair) (and (= (length (children pair)) 2) (id (car (children pair)))))
                  (list-tail args skip)))
        (when (= skip 1)
          (for-each (lambda (key)
                      (unless (member key seen)
                        (issue name (format "missing required field ~a" key))))
                    (filter-map id (cddr (children (decl-form d)))))))))
  (when (equal? (path-extension (buffer-path b)) "moi")
    (walk-identifiers b
      (lambda (a stack)
        (let* ([s (id a)] [parts (reverse (split-dots s))])
          (when (and (pair? stack) (eq? a (nth (children (car stack)) 0)))
            (cond [(extension-rule b (car stack))
                   => (lambda (rule)
                        (set! result (append (reverse (extension-issues (car stack) rule)) result)))]))
          (when (and (pair? stack) (eq? a (nth (children (car stack)) 0))
                     (type? (lookup (bindings b) s)))
            (let ([owner (record-call (append (locals b stack (start a)) (bindings b)) (car stack))])
              (when (and owner (not (eq? b (decl-source (car owner)))))
                (check-call a (car stack) owner))))
          (when (and (pair? (cdr parts)) (not (starts? s ":")) (not (member "" parts)))
            (let* ([xs (append (locals b stack (start a)) (bindings b))]
                   [type (receiver xs (reverse (cdr parts)) #f #f)])
              (when (and type (not (field-entry type (car parts))))
                (set! result
                  (cons (make-issue (- (end a) (string-length (car parts))) (end a)
                          (format "~a has no field ~a" (id (decl-token type)) (car parts))) result)))))))))
  (reverse result))
(define (diagnostics b)
  (append (frontend-issues b) (field-issues b)))
