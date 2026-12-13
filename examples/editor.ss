(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi theme) theme:))

;; A local draft. No messages or credentials leave this example.
(define initial '#("سلام دنیا\nمرحبا بالعالم" "" "" ""))
(define (update model event)
  (case (car event)
    [(change)
     (let ([next (vector-copy model)])
       (vector-set! next (cadr event) (caddr event))
       next)]
    [(reset) initial]
    [else model]))

(define (view model)
  (define (change i) (lambda (text) (list 'change i text)))
  (define (entry i name mode)
    (ui:input-mode mode (ui:field i name (vector-ref model i) (change i))))
  (define email (vector-ref model 1))
  (define error-message
    (and (not (string=? email "")) (not (memv #\@ (string->list email)))
         "Include @ in the email address"))
  (ui:themed theme:day
    (ui:inset 'page 14
      (ui:scroll-view 'scroll 'vertical
        (ui:column 'form 8 'center
          (ui:type-style 'title (ui:label 'heading "Write a note"))
          (ui:text-area 0 "Note" (vector-ref model 0) (change 0))
          (ui:validation-error error-message (entry 1 "Email" 'email))
          (entry 2 "Number" 'number)
          (entry 3 "Password" 'password)
          (ui:button 'reset "Reset draft" '(reset)))))))

(ui:run initial update view)
