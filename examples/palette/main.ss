(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi theme) t:)
        (prefix (moi clipboard) clip:) (swatches))

;; Keep the choices and clipboard feedback in the model. The packages own no app state.
(define-record-type palette (fields hue shade message))
(define (color m) (list-ref (ramp (palette-hue m)) (palette-shade m)))
(define (update m event)
  (let ([h (palette-hue m)] [i (palette-shade m)])
    (case (car event)
      [(pick) (make-palette h (cadr event) #f)]
      [(rotate) (make-palette (modulo (+ h (cadr event)) 360) i #f)]
      [(copy)
       (make-palette h i
         (if (clip:write-text! (hex-color (color m))) "Copied" "Clipboard unavailable"))]
      [else m])))

(define ink
  (t:derive t:night '(color background #x14181e) '(color surface #x1e252c)
    '(color accent #xb7efcc) '(color control #x293039) '(color text #xfffaf0)))
(ui:define-component (view m)
  (define hue (palette-hue m))
  (ui:themed ink
    (ui:inset 'page 20
      (ui:column 'studio 14 'center
        (ui:spacer 'top)
        (ui:type-style 'caption (ui:label 'headline "P A L E T T E"))
        (ui:type-style 'title (ui:label 'value (hex-color (color m))))
        (apply ui:row 'ramp 6 'center
          (map (lambda (rgb i)
                 (swatch-button (format "shade-~a" i) rgb (= (palette-shade m) i) (list 'pick i)))
               (ramp hue) '(0 1 2 3 4)))
        (ui:row 'hue 10 'center
          (ui:button 'prev "−15°" '(rotate -15))
          (ui:size 84 #f (ui:label 'degrees (format "Hue ~a°" hue)))
          (ui:button 'next "+15°" '(rotate 15)))
        (ui:selected #t (ui:button 'copy (or (palette-message m) "Copy hex") '(copy)))
        (ui:spacer 'bottom)))))

(ui:system-bars! #f #f)
(ui:run (make-palette 165 2 #f) update view)
