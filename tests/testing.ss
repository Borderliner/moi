(import (chezscheme) (moi test) (moi private test-runner)
        (prefix (moi test screen) screen/) (prefix (moi view tree) tree/))

(test "Expectations evaluate left to right, exactly once"
  (let ([actual 1] [wanted 2] [calls '()])
    (expect (begin (set! calls (cons 'left calls)) (+ actual 1))
      => (begin (set! calls (cons 'right calls)) wanted))
    (expect calls => '(right left))
    (expect-near (+ .1 .2) => .3 1e-8)
    (expect-near 3 => 4 1)
    (expect-raises error? (expect-near 0 => 0 -1))
    (expect-raises error? (expect-raises error? 1))
    (expect-raises assertion-violation?
      (expect-raises error? (assertion-violation 'test "wrong kind")))))

(test "Fixtures release once on early escape and exception"
  (let ([log '()])
    (define (record x) (set! log (cons x log)))
    (call/cc (lambda (exit)
      (with-fixture [item 'first (record item)] (exit #t))))
    (expect-raises error?
      (with-fixture [item 'second (record item)] (expect #f)))
    (expect log => '(second first))))

(test "Rows are independent and excluded inputs are not evaluated"
  (let ([out (open-output-string)] [err (open-output-string)] [n 0])
    (parameterize ([current-output-port out] [current-error-port err])
      (expect (run-file "RoW" (lambda ()
        (test "excluded" (error 'skip "not selected"))
        (test-each "row" [x expected]
          [[(begin (set! n (add1 n)) 2) 3] [5 5]]
          (expect x => expected)))) => '(1 1 1))
      (expect (run-file "[2]" (lambda ()
        (test-each "row" [x] [[(error 'skip "not selected")] [1]]
          (expect x => 1)))) => '(1 0 1)))
    (expect n => 1)
    (expect (positive? (string-length (get-output-string err))))))

(test "Table labels must be nonempty before appending row numbers"
  (expect-raises error? (test-each "" [n] [[1]] (void)))
  (expect-raises error? (test-each #f [n] [[1]] (void))))

(test "Bad test syntax fails at expansion"
  (for-each (lambda (form)
      (expect-raises syntax-violation? (expand form (environment '(chezscheme) '(moi test)))))
    '((test-each "wrong width" [a b] [[1]] #t)
      (test-each "empty" [a] [] #t)
      (expect 3 = 3)
      (expect-near 5 => 4))))

(test "Headless button input, reconciliation and pixel tolerances"
  (define (button label) (tree/button 'save label '(save)))
  (define page (screen/mount (button "Save") 320 60))
  (expect (screen/text page 'save) => "Save")
  (expect (screen/tap! page 'save .1) => '(save))
  (expect (eq? page (screen/render! page (button "Done") 300 50)))
  (screen/advance! page .1)
  (expect (screen/text page 'save) => "Done")
  (expect-raises error? (screen/node page 'absent))
  (let ([a #vu8(0 1 2 3)] [b #vu8(1 1 2 4)])
    (expect (screen/pixel-differences a b 1 1 0) => 1)
    (expect (screen/pixel-differences a b 1 1 1) => 0)
    (expect-raises error? (screen/pixel-differences a b 2 1 1))))
