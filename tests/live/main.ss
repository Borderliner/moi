(import (chezscheme) (prefix (moi view) view/) (prefix (moi canvas) canvas/) (prefix (moi reactive) r:) (moi storage) (counter))
(define path
  (or (getenv "MOI_TEST_REPORT")
      (string-append (preferences-directory "live-test") "report")))
(define (view state)
  (view/memo 'increment (counter-count state)
    (lambda ()
      (let ([name (format "First ~a~a" (counter-count state) (r:get badge))])
        (view/paint
          (lambda (tree node)
            (canvas/region 'counter (view/node-bounds node)
              (view/default-paint tree node))
            (call-with-output-file path
              (lambda (p)
                (fprintf p "~a ~a ~a" name (view/node-id node) (eq? node (view/focused tree))))
              'replace))
          (view/button 'increment name '(increment)))))))
(view/run (make-counter) update view)
