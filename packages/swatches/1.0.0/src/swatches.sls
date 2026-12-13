(library (swatches)
  (export ramp hex-color swatch-button)
  (import (chezscheme) (spectrum) (prefix (moi ui) ui:)
          (prefix (moi canvas) c:) (prefix (moi layout) l:))
  (define (ramp hue)
    (map (lambda (s v) (hsv->rgb hue s v))
         '(15 38 62 76 84) '(99 97 91 70 42)))
  (define (hex-color rgb)
    (unless (and (fixnum? rgb) (<= 0 rgb #xffffff))
      (error 'hex-color "expected packed RGB" rgb))
    (string-upcase (format "#~6,'0x" rgb)))
  (define (swatch-button key rgb selected? event)
    (define (paint tree node)
      (let* ([box (ui:node-bounds node)]
             [focus? (and (ui:focus-visible? tree) (eq? node (ui:focused tree)))]
             [pressed? (eq? node (ui:pressed tree))]
             [edge (cond [pressed? 6] [focus? 5] [selected? 4] [(eq? node (ui:hovered tree)) 2] [else 0])])
        (when (> edge 0)
          (c:rounded-rect box 15 (if focus? #xffaa45 #xffffff))
          (c:rounded-rect (l:inset box 2) 13 #x162322))
        (c:rounded-rect (l:inset box edge) (- 15 edge) rgb)))
    (ui:size 48 64
      (ui:selected selected?
        (ui:paint paint (ui:button key (hex-color rgb) event))))))
