(import (chezscheme) (prefix (moi ui) ui:))

(define items (list->vector (iota 10000)))

(define (update selection event)
  (if (eq? (car event) 'pick) (cadr event) selection))

(define (view selection)
  (ui:column 'page 8 'center
    (ui:label 'selection (if selection (format "Selected ~d" selection) "Choose a row"))
    (ui:lazy-column 'list items values
      (lambda (item)
        (ui:inset 'row 4
          (ui:selected (eqv? item selection)
            (ui:button 'pick (format "Row ~d" item) (list 'pick item)))))
      56)
    (ui:label 'total "10,000 rows")))

(ui:run #f update view)
