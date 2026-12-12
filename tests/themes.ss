(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi theme) t:))
;; --smoke taps the center of the first button and then the second one.
(define (update stage event)
  (if (eq? (car event) 'switch) (+ stage 1) stage))
(define (view stage)
  (define theme (list-ref (list t:night t:day t:high-contrast) stage))
  (define local (t:derive t:day '(font family "test.ttf") '(radius control 0)))
  (ui:themed theme
    (ui:inset 'page 'xl
      (ui:column 'sample 0 'center
        (ui:size #f 200 (ui:surface 'panel 'glass 'lg
          (ui:column 'fields 'sm 'center
            (ui:type-style 'title (ui:label 'headline "A title"))
            (ui:field 'name "Name" "Hello" (lambda (_) #f))
            (ui:checkbox 'check "Checked" #t '(toggle)))))
        (ui:spacer 'gap)
        (ui:size #f 80 (ui:selected #t (ui:button 'first "Primary" '(switch))))
        (ui:themed local (ui:size #f 80 (ui:button 'nested "Custom font" '(switch))))
        (ui:spacer 'gap2)
        (ui:size #f 100 (ui:button 'second "Next theme" '(switch)))))))
(ui:run 0 update view)
