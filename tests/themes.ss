(import (chezscheme) (prefix (moi view) view/) (prefix (moi theme) t:))
;; --smoke taps the center of the first button and then the second one.
(define (update stage event)
  (if (eq? (car event) 'switch) (+ stage 1) stage))
(define (view stage)
  (define theme (list-ref (list t:night t:day t:high-contrast) stage))
  (define local (t:derive t:day '(font family "test.ttf") '(radius control 0)))
  (view/themed theme
    (view/inset 'page 'xl
      (view/column 'sample 0 'center
        (view/size #f 200 (view/surface 'panel 'glass 'lg
          (view/column 'fields 'sm 'center
            (view/type-style 'title (view/label 'headline "A title"))
            (view/field 'name "Name" "Hello" (lambda (_) #f))
            (view/checkbox 'check "Checked" #t '(toggle)))))
        (view/spacer 'gap)
        (view/size #f 80 (view/selected #t (view/button 'first "Primary" '(switch))))
        (view/themed local (view/size #f 80 (view/button 'nested "Custom font" '(switch))))
        (view/spacer 'gap2)
        (view/size #f 100 (view/button 'second "Next theme" '(switch)))))))
(view/run 0 update view)
