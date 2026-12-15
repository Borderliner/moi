(import (chezscheme) (prefix (moi container) container/) (prefix (moi theme) t:))
;; --smoke taps the center of the first button and then the second one.
(define (update stage event)
  (if (eq? (car event) 'switch) (+ stage 1) stage))
(define (view stage)
  (define theme (list-ref (list t:night t:day t:high-contrast) stage))
  (define local (t:derive t:day '(font family "test.ttf") '(radius control 0)))
  (container/themed theme
    (container/inset 'page 'xl
      (container/column 'sample 0 'center
        (container/size #f 200 (container/surface 'panel 'glass 'lg
          (container/column 'fields 'sm 'center
            (container/type-style 'title (container/label 'headline "A title"))
            (container/field 'name "Name" "Hello" (lambda (_) #f))
            (container/checkbox 'check "Checked" #t '(toggle)))))
        (container/spacer 'gap)
        (container/size #f 80 (container/selected #t (container/button 'first "Primary" '(switch))))
        (container/themed local (container/size #f 80 (container/button 'nested "Custom font" '(switch))))
        (container/spacer 'gap2)
        (container/size #f 100 (container/button 'second "Next theme" '(switch)))))))
(container/run 0 update view)
