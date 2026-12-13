(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi theme) t:) (app model))

;; Choose t:day or t:high-contrast, or derive a custom theme.
(define appearance t:night)

(ui:define-component (view count)
  (ui:themed appearance
    (ui:inset 'page 'xl
      (ui:column 'counter 'md 'center
        (ui:spacer 'top)
        (ui:type-style 'title (ui:label 'hello "Hello, moi!"))
        (ui:label 'count (format "Taps  ~a" count))
        (ui:selected #t (ui:button 'add "Add one" '(increment)))
        (ui:disabled (zero? count) (ui:button 'reset "Reset" '(reset)))
        (ui:spacer 'bottom)))))

(ui:run initial update view)
