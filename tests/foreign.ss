;; Read declarations as data. Never load a plugin or evaluate its source.
(import (chezscheme) (only (moi test) expect))
(define symbols (make-hashtable string-hash string=?))
(define count 0)
(define (foreign! table file symbol args result)
  ;; Bytevectors and raw addresses have the same C pointer ABI. Several
  ;; copy functions deliberately use both views for input and output.
  (define (abi type) (if (eq? type 'u8*) 'void* type))
  (let ([shape (list (map abi args) (abi result))]
        [previous (hashtable-ref table symbol #f)])
    (when (and previous (not (equal? shape (cdr previous))))
      (error 'foreign-procedure "conflicting declarations" symbol previous (cons file shape)))
    (hashtable-set! table symbol (cons file shape))))
(define (visit file x)
  (when (pair? x)
    (case (car x)
      [(quote quasiquote syntax quasisyntax) (void)]
      [(foreign-procedure)
       (let ([args (if (eq? (cadr x) '__collect_safe) (cddr x) (cdr x))])
         (when (and (list? args) (= (length args) 3) (string? (car args)))
           (apply foreign! symbols file args)
           (set! count (+ count 1))))]
      [else (let loop ([xs x])
              (when (pair? xs) (visit file (car xs)) (loop (cdr xs))))])))
(define (scan file)
  (cond [(file-symbolic-link? file) (void)]
        [(file-directory? file)
         (for-each (lambda (item)
                     (unless (member item '(".git" "build" "dist" "node_modules" "target"))
                       (scan (string-append file "/" item))))
                   (directory-list file))]
        [(or (member (path-extension file) '("sls" "ss" "moi"))
             (and (equal? (path-extension file) "in") (equal? (path-extension (path-root file)) "sls")))
         (call-with-input-file file
           (lambda (port)
             (let loop ()
               (let ([x (read port)])
                 (unless (eof-object? x) (visit file x) (loop))))))]))
(let ([t (make-hashtable string-hash string=?)])
  (foreign! t "in" "copy" '(void* u8* size_t) 'void*)
  (foreign! t "out" "copy" '(u8* void* size_t) 'void*)
  (expect (guard (e [(error? e) #t]) (foreign! t "bad" "copy" '(int) 'void*) #f))
  (expect (guard (e [(error? e) #t]) (foreign! t "bad" "copy" '(u8* void* size_t) 'int) #f)))
(for-each scan (append '("scheme" "tools") (command-line-arguments)))
(expect (positive? count))
(printf "PASS ~a native declarations, ~a distinct symbols\n" count (hashtable-size symbols))
