;; The compiler, editor, build planner, preview and REPL share one import
;; grammar. Lower the header only. Chez owns binding identity and re-exports.
(define application-prelude
  '((except (chezscheme) define lambda case-lambda define-record-type
            define-syntax include alias module)
    (moi syntax)
    (only (moi private language) moi-source moi-form)))

(define (application-imports where imports)
  (define prefixes '())
  (define (bad message form)
    (error 'import (format "~a: ~a" where message) form))
  (define (part s start end spec)
    (unless (and (< start end)
                 (or (char-alphabetic? (string-ref s start)) (char=? #\_ (string-ref s start)))
                 (let loop ([i (+ start 1)])
                   (or (= i end)
                       (let ([c (string-ref s i)])
                         (and (or (char-alphabetic? c) (char-numeric? c) (memv c '(#\- #\_)))
                              (loop (+ i 1)))))))
      (bad "expected a library path or path:alias, such as moi/canvas or moi/canvas:draw" spec))
    (string->symbol (substring s start end)))
  (define (path spec qualify?)
    (unless (symbol? spec) (bad "expected a library path" spec))
    (let* ([s (symbol->string spec)] [n (string-length s)])
      (let loop ([i 0] [start 0] [parts '()])
        (cond
          [(and (< i n) (char=? #\/ (string-ref s i)))
           (loop (+ i 1) (+ i 1) (cons (part s start i spec) parts))]
          [(or (= i n) (char=? #\: (string-ref s i)))
           (let* ([leaf (part s start i spec)] [lib (reverse (cons leaf parts))]
                  [alias (if (= i n) leaf (part s (+ i 1) n spec))])
             (when (and (not qualify?) (< i n))
               (bad "an alias requires a qualified import" spec))
             (if qualify?
                 (list 'prefix lib (string->symbol (string-append (symbol->string alias) "/")))
                 lib))]
          [else (loop (+ i 1) start parts)]))))
  ;; In a selector, the path names the original library. Thus
  ;; (only app/model update) introduces update, with no implicit prefix.
  (define (lower spec qualify?)
    (cond
      [(symbol? spec) (path spec qualify?)]
      [(not (and (list? spec) (pair? spec))) (bad "expected a library or import set" spec)]
      [(eq? (car spec) 'open)
       (unless (= (length spec) 2) (bad "expected (open library/path)" spec))
       (path (cadr spec) #f)]
      [(memq (car spec) '(only except rename prefix))
       (when (null? (cdr spec)) (bad "missing import set" spec))
       (cons (car spec) (cons (lower (cadr spec) #f) (cddr spec)))]
      [else spec]))
  (define (visit spec)
    (unless (and (list? spec) (pair? spec))
      (bad "expected a library or import set" spec))
    (case (car spec)
      [(prefix)
       (unless (and (= (length spec) 3) (symbol? (caddr spec)))
         (bad "expected (prefix (library-name) name/)" spec))
       (let* ([id (caddr spec)] [s (symbol->string id)] [last (- (string-length s) 1)])
         (unless (and (> last 0) (char=? (string-ref s last) #\/)
                      (not (exists (lambda (c) (memv c '(#\/ #\: #\.)))
                             (string->list (substring s 0 last)))))
           (bad "use a namespace ending in / such as ui/" id))
         (when (memq id prefixes)
           (bad "duplicate namespace, use path:alias to choose another name" id))
         (set! prefixes (cons id prefixes)))
       (visit (cadr spec))]
      [(only except rename)
       (when (null? (cdr spec)) (bad "missing import set" spec))
       (visit (cadr spec))]
      [(chezscheme scheme rnrs for library)
       (bad "use the application prelude or import a .sls library" spec)]
      [else
       (when (or (equal? spec '(moi syntax))
                 (and (eq? (car spec) 'moi) (pair? (cdr spec)) (eq? (cadr spec) 'private)))
         (bad "use the application prelude and public libraries" spec))]))
  (map (lambda (item)
         (let ([spec (lower item #t)])
           (visit spec)
           spec))
       imports))
