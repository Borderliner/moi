(import (chezscheme) (prefix (moi json) json:))
(include "tools/editor/source.ss")
(include "tools/editor/frontend.ss")
(include "tools/editor/index.ss")
(include "tools/editor/protocol.ss")
(include "tools/editor/features.ss")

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
;; Validate every exported name through the same re-export and lookup path
;; as a client. Examples may refer to a model in scope, so read them without
;; running application code. Check procedure call arity against the index.
(define (check-help lib)
  (define entries (exports-for sdk-root (module-path sdk-root lib)))
  (assert (pair? entries))
  (for-each
    (lambda (entry)
      (let* ([name (string-append "sample/" (car entry))]
             [d (cdr entry)] [g (guide-for d)])
        (unless g (error 'help "missing public reference" lib name))
        (let* ([example (example-text name (guide-example g))]
               [b (parse example)] [args (parameters d)])
          (unless (and (positive? (string-length (guide-summary g)))
                       (positive? (string-length (guide-result g)))
                       (pair? (buffer-forms b)) (null? (buffer-errors b)))
            (error 'help "invalid documentation or example" lib name example))
          (when (and (pair? args) (not (guide-shapes g)))
            (let ([found? #f])
              (define (visit a)
                (when (equal? (id (nth (children a) 0)) name)
                  (set! found? #t)
                  (let ([arity (length (cdr (children a)))])
                    (unless (exists (lambda (p)
                                      (if (variadic? p) (>= arity (- (length p) 1))
                                          (= arity (length p)))) args)
                      (error 'help "wrong example arity" name example args))))
                (for-each visit (children a)))
              (for-each visit (buffer-forms b))
              (unless found? (error 'help "missing call in example" name example)))))))
    entries))
(for-each check-help '((moi syntax) (moi views) (moi ui) (moi controls) (moi navigation ui)))
(let* ([ui (exports-for sdk-root (module-path sdk-root '(moi ui)))]
       [tree (lookup ui "make-tree")] [direction (lookup ui "node-direction")])
  (assert (equal? (detail "make-tree" tree) "(make-tree)"))
  (assert (equal? (detail "node-direction" direction) "(node-direction node)"))
  (assert (not (eq? (guide-for direction) (guide-for (lookup ui "direction"))))))
(display "PASS public editor help, diagnostics and idempotent, datum-preserving formatting\n")
