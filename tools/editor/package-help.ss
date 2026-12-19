;; Metadata travels with the exact source archive selected by the resolver.
;; A different package version, alias or local lookalike cannot claim a guide.
(include "tools/editor/metadata.ss")
(define archive-prefix (path+ sdk-root "build/editor-packages/"))
(define legacy-guides
  (delay
    (let ([path (path+ sdk-root "registry/legacy-editor.json")])
      (if (file-regular? path) (vector->list (json:parse (source-text path))) '()))))
(define (legacy-metadata sha)
  (let ([group (find (lambda (item) (member sha (vector->list (json:ref item "archives"))))
                     (force legacy-guides))])
    (and group (json:ref group "libraries"))))
(define metadata-cache (make-hashtable string-hash string=?))
(define (archive-metadata sha)
  (let* ([root (path+ archive-prefix sha)] [file (path+ root "moi-editor.json")])
    (cond
      [(hashtable-contains? metadata-cache sha) (hashtable-ref metadata-cache sha #f)]
      [(file-regular? file)
       ;; Inspections never execute a package or follow a metadata path.
       ;; A broken cache must not take completion down for other libraries.
       (let ([libraries
              (guard (e [else #f])
                (call-with-port (open-file-input-port file)
                  (lambda (p)
                    (read-editor-metadata (get-bytevector-n p 262145) (lambda (id) #t)))))])
         (hashtable-set! metadata-cache sha libraries)
         libraries)]
      [else (legacy-metadata sha)])))
(define (package-entry d)
  (let ([path (and d (origin d))])
    (and path (decl-original d) (starts? path archive-prefix)
         (let* ([i (string-length archive-prefix)] [j (+ i 64)] [n (string-length path)])
           (and (> n (+ j 5)) (char=? (string-ref path j) #\/)
                (equal? (substring path (- n 4) n) ".sls")
                (let* ([libs (archive-metadata (substring path i j))]
                       [entries (and libs (json:ref libs (substring path (+ j 1) (- n 4))))])
                  (and entries (json:ref entries (symbol->string (decl-original d))))))))))
;; Package prose is plain text in a Markdown hover. Keep image URLs,
;; command links and HTML in the text, never in the rendered markup.
(define (package-prose text)
  (let ([out (open-output-string)])
    (string-for-each
      (lambda (c)
        (when (memv c '(#\\ #\[ #\] #\< #\> #\` #\* #\_ #\#)) (write-char #\\ out))
        (write-char c out))
      text)
    (get-output-string out)))
(define (package-guide d)
  (let ([entry (package-entry d)])
    (and entry
         (let ([args (json:ref entry "signatures")])
           (make-guide (and args (map vector->list (vector->list args)))
                       (package-prose (json:ref entry "summary"))
                       (package-prose (json:ref entry "returns")) (json:ref entry "example"))))))
(define (decl-syntax d)
  (and d (eq? (head (decl-form d)) 'define-syntax)
       (let ([entry (package-entry d)]) (and entry (json:ref entry "syntax")))))

;; Use the resolved binding, never the spelling. A local definition shadows
;; an imported macro for formatting, completion and diagnostics alike.
(define (extension-binding b tag outer)
  (let* ([rules (or (hashtable-ref extensions b #f)
                    (let ([index (make-eq-hashtable)])
                      (for-each
                        (lambda (entry)
                          (let ([rule (decl-syntax (cdr entry))])
                            (when (and rule (eq? (cdr entry) (lookup (bindings b) (car entry))))
                              (hashtable-set! index (string->symbol (car entry)) rule))))
                        (bindings b))
                      (hashtable-set! extensions b index)
                      index))]
         [rule (hashtable-ref rules tag #f)])
    (and rule (not (lookup outer (symbol->string tag))) rule)))
(define (extension-rule b form)
  (let* ([tag (head form)] [rule (and (symbol? tag) (extension-binding b tag '()))])
    (and rule
         ;; A binding starts at the identifier, one character past the
         ;; opening bracket. Look there so [syntax-name value] in a let
         ;; cannot be mistaken for an invocation of the imported macro.
         (let* ([pos (start (car (children form)))] [stack (memq form (ancestors b pos))])
           (and stack (not (exists (lambda (a) (or (literal? a) (memq (head a) '(import export)))) (cdr stack)))
                (not (lookup (locals b (cdr stack) pos) (symbol->string tag))) rule)))))
(define (extension-break b form)
  (let ([rule (and (pair? (children form)) (extension-rule b form))])
    (and rule (list-tail (children form) (min (length (children form)) (+ 1 (json:ref rule "header" 0)))))))
(define (extension-locals rule xs pos)
  (define (bind header spec body-start)
    (let* ([i (json:ref spec "bind" 0)] [arg (and (> i 0) (nth header i))])
      (if (and (id arg) (or (inside? arg pos) (> pos body-start))) (list arg) '())))
  (let ([layout (json:ref rule "layout")])
    (cond
      [(equal? layout "body")
       (let* ([header (nth xs (json:ref rule "header"))] [i (json:ref rule "bind" 0)]
              [name (and (> i 0) (nth (children (nth xs i)) 0))])
         (if (and header (id name) (or (inside? name pos) (> pos (end header)))) (list name) '()))]
      [(equal? layout "clauses")
       (let* ([arm (find (lambda (a) (inside? a pos)) (cdr xs))]
              [header (nth (children arm) 0)] [parts (children header)]
              [clause (and (pair? parts) (json:ref (json:ref rule "clauses") (id (car parts))))])
         (if clause (bind parts clause (end header)) '()))]
      [else '()])))
(define (extension-issues call rule)
  (define args (cdr (children call)))
  (define layout (json:ref rule "layout"))
  (define errors '())
  (define (issue a text) (set! errors (cons (make-issue (start a) (end a) text) errors)))
  (cond
    [(equal? layout "body")
     (let ([i (json:ref rule "bind" 0)])
       (when (<= (length args) (json:ref rule "header")) (issue call "Expected a body after the header."))
       (when (and (> i 0) (nth args (- i 1)))
         (let* ([header (nth args (- i 1))] [names (children header)])
           (unless (and (= 1 (length names)) (id (car names))) (issue header "Expected [name].")))))]
    [(equal? layout "rows")
     (let ([seen '()] [n (json:ref rule "minItems")])
       (when (null? args) (issue call "Expected at least one row."))
       (for-each
         (lambda (a)
           (let* ([xs (children a)] [key (id (nth xs 0))])
             (cond [(< (length xs) n) (issue a (format "Expected at least ~a items per row." n))]
                   [(json:ref rule "unique")
                    (cond [(not key) (issue a "Expected an identifier as the row key.")]
                          [(member key seen) (issue (car xs) (format "Duplicate row key ~a." key))]
                          [else (set! seen (cons key seen))])])))
         args))]
    [else
     (let ([clauses (json:ref rule "clauses")] [ordinary? #f])
       (for-each
         (lambda (a)
           (let* ([items (children a)] [header (nth items 0)] [parts (children header)]
                  [op (id (nth parts 0))] [spec (and op (json:ref clauses op))])
             (cond
               [(not spec) (issue a (format "Expected a clause starting with ~a." (join (map car (json:members clauses)) " or ")))]
               [else
                (if (json:ref spec "last")
                    (unless (eq? a (car (last-pair args))) (issue a (format "~a must be last." op)))
                    (set! ordinary? #t))
                (let ([n (json:ref spec "arguments")] [i (json:ref spec "bind" 0)])
                  (cond [(not (= (+ n 1) (length parts))) (issue header (format "Expected ~a arguments after ~a." n op))]
                        [(and (> i 0) (not (id (nth parts i)))) (issue (nth parts i) "Expected a binding name.")]))
                (when (null? (cdr items)) (issue a "Expected a clause body."))])))
         args)
       (unless ordinary? (issue call "Expected at least one non-final clause.")))])
  (reverse errors))
