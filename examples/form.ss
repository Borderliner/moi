(import (chezscheme) (prefix (moi ui) ui:))

(define (update model event)
  (case (car event)
    [(rename) (cons (cadr event) (cdr model))]
    [(toggle) (cons (car model) (not (cdr model)))]
    [(reset) (cons "" #f)]
    [else model]))

(define (view model)
  (let ([name (car model)] [excited? (cdr model)])
    (ui:inset 'page 20
      (ui:column 'form 10 'center
        (ui:spacer 'top)
        (ui:label 'hello
          (format "Hello, ~a~a" (if (string=? name "") "moi" name) (if excited? "!" ".")))
        (ui:field 'name "Your name" name (lambda (text) (list 'rename text)))
        (ui:checkbox 'excited "Add excitement" excited? '(toggle))
        (ui:disabled (and (string=? name "") (not excited?))
          (ui:button 'reset "Reset" '(reset)))
        (ui:spacer 'bottom)))))

(ui:run (cons "" #f) update view)
