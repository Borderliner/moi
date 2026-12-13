(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi reactive) r:) (moi storage) (counter))
(define path
  (or (getenv "MOI_TEST_REPORT")
      (string-append (preferences-directory "live-test") "report")))
(define (view state)
  (ui:memo 'increment (counter-count state)
    (lambda ()
      (let ([name (format "First ~a~a" (counter-count state) (r:get badge))])
        (ui:paint
          (lambda (tree node)
            (ui:default-paint tree node)
            (call-with-output-file path
              (lambda (p)
                (fprintf p "~a ~a ~a" name (ui:node-id node) (eq? node (ui:focused tree))))
              'replace))
          (ui:button 'increment name '(increment)))))))
(ui:run (make-counter) update view)
