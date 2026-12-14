(import (chezscheme))
(include "tools/editor/source.ss")
(include "tools/editor/frontend.ss")

(define (parse s) (read-buffer "test.moi" s))
(define (issues s) (frontend-issues (parse s)))
(define text
  "(import)\r\n(defn  f [x]\r\n (list   \"a   b\"   '[  a  b ]  #\\; #; (def  k   3)  x)) ; trailing\r\n")
(define expected
  "(import)\r\n(defn f [x]\r\n  (list \"a   b\" '[  a  b ] #\\; #; (def  k   3)  x)) ; trailing\r\n")
(assert (equal? expected (format-buffer (parse text))))
(assert (equal? expected (format-buffer (parse expected))))
(assert (pair? (issues "(import) (defn x [a)")))
(assert (null? (issues "(import) (def x 'define) (defn sum [x] (+ x 1))")))
(assert (= 10 (issue-from (car (issues "(import) (define bad 1)")))))
(assert (equal? "unsupported property"
                (issue-message (car (issues "(import (prefix (moi views) ui/)) (ui/text 3 (bad 4))")))))
(assert (pair? (issues "(import (prefix (shop) shop:))")))
;; No app code is evaluated by an editor or lint pass.
(assert (null? (issues "(import) (error 'test \"must not run\")")))
(for-each
  (lambda (path)
    (let* ([b (read-buffer path (source-text path))]
           [s (format-buffer b)] [again (read-buffer path s)])
      (unless (and (null? (frontend-issues b))
                   (equal? (map raw (buffer-forms b)) (map raw (buffer-forms again)))
                   (equal? (format-buffer again) s))
        (error 'examples "invalid example or unstable formatting" path))))
  (source-files "examples" '("moi")))
(display "PASS editor diagnostics and idempotent, datum-preserving formatting\n")
