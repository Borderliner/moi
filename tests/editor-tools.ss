(import (chezscheme) (prefix (moi json) json:))
(include "tools/editor/source.ss")
(include "tools/editor/frontend.ss")
(include "tools/editor/index.ss")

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
      (unless (and (null? (diagnostics b))
                   (equal? (map raw (buffer-forms b)) (map raw (buffer-forms again)))
                   (equal? (format-buffer again) s))
        (error 'examples "invalid example or unstable formatting" path))))
  (source-files "examples" '("moi")))
(define (assert-resolved file key expected token)
  (let* ([b (get-buffer (path+ sdk-root file))] [d (resolve (bindings b) key)])
    (assert d)
    (assert (equal? (path+ sdk-root expected) (buffer-path (decl-source d))))
    (assert (equal? token (id (decl-token d))))))
(assert-resolved "tests/language/main.moi" "store/sample.owner.name" "tests/language/shop.moi" "name")
(assert-resolved "tests/language/main.moi" "twice" "tests/language/sample.sls" "twice")
(assert-resolved "examples/palette/main.moi" "ramp" "packages/swatches/1.0.0/src/swatches.sls" "ramp")
(assert-resolved "examples/tasks/main.moi" "host/button" "scheme/moi/ui/tree.sls" "button")
(define (check s) (diagnostics (read-buffer (path+ sdk-root "test.moi") s)))
(assert (null? (check "(import) (defstruct Task [id]) (defn view [task] task.unknown)")))
(assert (equal? "Task has no field missing"
         (issue-message (car (check "(import) (defmodel Task [id 1]) (def t (make-Task)) t.missing")))))
(let* ([path (path+ sdk-root "examples/tasks/probe.moi")]
       [probe (lambda (field)
                (diagnostics
                  (read-buffer path
                    (format "(import (prefix (tasks card) t/)) (defn view [(fields t/Task ~a)] #t)" field))))])
  (assert (null? (probe "title")))
  (assert (equal? "unknown field" (issue-message (car (probe "titl"))))))
(display "PASS editor diagnostics and idempotent, datum-preserving formatting\n")
