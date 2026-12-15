(import (chezscheme) (prefix (moi container) container/) (prefix (moi reactive) r:) (moi storage) (counter))
(define path
  (or (getenv "MOI_TEST_REPORT")
      (string-append (preferences-directory "live-test") "report")))
(define (view state)
  (container/memo 'increment (counter-count state)
    (lambda ()
      (let ([name (format "First ~a~a" (counter-count state) (r:get badge))])
        (container/paint
          (lambda (tree node)
            (container/default-paint tree node)
            (call-with-output-file path
              (lambda (p)
                (fprintf p "~a ~a ~a" name (container/node-id node) (eq? node (container/focused tree))))
              'replace))
          (container/button 'increment name '(increment)))))))
(container/run (make-counter) update view)
