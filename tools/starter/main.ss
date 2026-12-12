(import (chezscheme) (prefix (moi ui) ui:) (app model))

(define (view count)
  (ui:inset 'page 20
    (ui:column 'counter 12 'center
      (ui:spacer 'top)
      (ui:label 'hello "Hello, moi!")
      (ui:label 'count (format "Taps  ~a" count))
      (ui:button 'add "Add one" '(increment))
      (ui:disabled (zero? count) (ui:button 'reset "Reset" '(reset)))
      (ui:spacer 'bottom))))

(ui:run initial update view)
