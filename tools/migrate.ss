;; Plan edits in Chez character offsets. Only replace tokens or known
;; punctuation, so comments, strings and formatting survive migration.
(import (chezscheme))
(define args (command-line-arguments))
(define file (car args))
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
(define (namespace id)
  (let* ([s (symbol->string (raw id))]
         [n (string-length s)]
         [suffix (cond [(and (>= n 2) (string=? (substring s (- n 2) n) "::")) 2]
                       [(and (> n 0) (char=? (string-ref s (- n 1)) #\:)) 1]
                       [else 0])])
    (cond
      [(> suffix 0)
       (let ([new (string-append (substring s 0 (- n suffix)) "/")])
         (set! prefixes (cons (cons s new) prefixes))
         (edit id new))]
      [(or (= n 0) (not (char=? (string-ref s (- n 1)) #\/)))
       (review id "choose a namespace ending in /")])))
(define (header spec libraries)
  (let ([s (raw spec)])
    (cond
      [(member s '((chezscheme) (moi syntax)))
       (if (exists (lambda (c) (memv c '(#\; #\#))) (string->list (substring text (start spec) (end spec))))
           (review spec "move the comments before removing this prelude import")
           (begin (report spec "remove implicit ~s" s) (remove-token spec)))]
      [(and (list? s) (= (length s) 3) (eq? (car s) 'prefix) (symbol? (caddr s)))
       (if (member (cadr s) '((chezscheme) (moi syntax)))
           (review spec "replace the prefixed prelude import manually")
           (begin
             (when (member (cadr s) '((moi) (moi ui) (moi container) (moi container tree) (moi state) (moi model)))
               (set! framework-prefixes (cons (symbol->string (caddr s)) framework-prefixes)))
             ;; In the old pair, (moi views) owned the named properties.
             ;; The current pair already uses (moi ui) for these.
             (let* ([lib (cadr s)] [id (caddr (parts spec))]
                    [target (cond [(equal? lib '(moi ui))
                                   (if (or (member '(moi views) libraries)
                                           (and (not (member '(moi container) libraries))
                                                (not (eq? (raw id) 'ui/))))
                                       "container" "ui")]
                                  [(equal? lib '(moi container)) "container"]
                                  [(equal? lib '(moi views)) "ui"]
                                  [else #f])])
               (if target
                   (let ([new (string-append target "/")])
                     (unless (eq? (cadr lib) (string->symbol target))
                       (edit (cadr (parts (cadr (parts spec)))) target))
                     (unless (string=? (symbol->string (raw id)) new)
                       (set! prefixes (cons (cons (symbol->string (raw id)) new) prefixes))
                       (edit id new)))
                   (namespace id)))))]
      [(and (pair? s) (memq (car s) '(only except for rename rnrs scheme)))
       (review spec "check selected or renamed imports and their bindings")])))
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
            (let ([libraries (map (lambda (s)
                                    (if (and (pair? s) (eq? (car s) 'prefix) (pair? (cdr s))) (cadr s) s))
                                  (cdr x))])
              (for-each (lambda (spec) (header spec libraries)) (cdr xs)))]
           [(and (eq? tag 'library) (>= (length xs) 4) (pair? (cadr x)))
            (for-each walk (cdddr xs))]
           [(memq tag '(define define-component))
            (cond
              [(and (>= (length x) 3) (pair? (cadr x)) (list? (cadr x)) (symbol? (caadr x)))
               (named h (cadr xs) (cddr xs))]
              [(and (= (length x) 3) (eq? tag 'define) (symbol? (cadr x)))
               (edit h "def") (for-each walk (cdr xs))]
              [else (review a "convert this definition manually")])]
           [(eq? tag 'event-case) (review h "lift this match into a two-argument defevent")]
           [(memq tag '(lambda case-lambda define-model))
            (if (and (eq? tag 'lambda) (or (null? (cdr x)) (not (list? (cadr x)))))
                (review h "use fn with & rest")
                (begin
                  (edit h (case tag [(lambda) "fn"] [(case-lambda) "fn case"] [else "defmodel"]))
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
            (loop next (cons x items)))))))
(unless (and (pair? forms) (pair? (raw (car forms))) (memq (car (raw (car forms))) '(library import)))
  (printf "~a:1:1  REVIEW  add an explicit import header~%" file) (exit 2))
(for-each walk forms)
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
