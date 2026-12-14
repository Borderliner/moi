;; Shared by the build driver and the development console. Import sets stay
;; native Chez data so the expander owns binding identity and re-exports.
(define application-prelude
  '((except (chezscheme) define lambda case-lambda define-record-type
            define-syntax include alias module)
    (moi syntax)
    (only (moi private language) moi-source moi-form)))

(define (application-imports where imports)
  (define prefixes '())
  (define (bad message form)
    (error 'import (format "~a: ~a" where message) form))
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
         (when (memq id prefixes) (bad "duplicate namespace" id))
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
  (for-each visit imports)
  imports)
