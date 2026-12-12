(import (chezscheme) (prefix (moi theme) t:) (prefix (moi ui) ui:)
        (prefix (moi layout) l:))

(define-record-type settings (fields palette name square? large?))
(define initial (make-settings 'night "" #f #f))

(define (update model event)
  (let ([palette (settings-palette model)] [name (settings-name model)]
        [square? (settings-square? model)] [large? (settings-large? model)])
    (case (car event)
      [(palette) (make-settings (cadr event) name square? large?)]
      [(rename) (make-settings palette (cadr event) square? large?)]
      [(shape) (make-settings palette name (not square?) large?)]
      [(scale) (make-settings palette name square? (not large?))]
      [(reset) initial]
      [else model])))

(define (appearance model)
  (let* ([base (case (settings-palette model)
                 [(day) t:day] [(contrast) t:high-contrast] [else t:night])]
         [shape (if (settings-square? model)
                    (t:derive base '(radius control 0) '(radius mark 0) '(radius panel 0))
                    base)])
    (if (settings-large? model)
        (t:derive shape '(type title 30) '(type control 20) '(space control 58)
                        '(space field 62) '(space sm 10))
        shape)))

(define (view model)
  (define theme (appearance model))
  (define name (settings-name model))
  (define (choice key title)
    (ui:selected (eq? key (settings-palette model))
      (ui:button key title (list 'palette key))))
  (define (preview)
    (ui:column 'preview 'sm 'center
      (ui:type-style 'title
        (ui:label 'hello (if (string=? name "") "Hello, moi!" (format "Hello, ~a!" name))))
      (ui:field 'name "Your name" name (lambda (text) (list 'rename text)))
      (ui:checkbox 'shape "Square corners" (settings-square? model) '(shape))
      (ui:checkbox 'scale "Larger type" (settings-large? model) '(scale))))
  (ui:themed theme
    (ui:inset 'page 'lg
      (ui:stack 'frame 'center 'center
        (ui:size (l:flex 1 0 460) #f
          (ui:transition 'move
            (ui:column 'studio 'md 'center
              (ui:spacer 'top)
              (ui:type-style 'display (ui:label 'title "Theme studio"))
              (ui:row 'palettes 'xs 'center
                (choice 'night "Night") (choice 'day "Day") (choice 'contrast "Contrast"))
              (ui:size #f (if (settings-large? model) 286 260)
                (ui:surface 'panel 'glass 'lg (preview)))
              (ui:button 'reset "Reset preview" '(reset))
              (ui:spacer 'bottom))))))))

(ui:run initial update view)
