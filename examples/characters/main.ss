(import (chezscheme) (characters model) (prefix (moi ui) ui:)
        (prefix (moi motion) m:) (prefix (moi layout) l:) (prefix (moi canvas) c:))

(define (code-line page)
  (define codes (page-codes page))
  (define (paint tree node)
    (let* ([box (ui:node-bounds node)] [w (l:width box)]
           [text (c:measure-text 15 codes)] [overflow (- (l:width text) w)]
           [dx (and (page-ready? page) (ui:marquee codes overflow))])
      (c:with ([clip box])
        (c:label (- (l:x box) (or dx 0)) (l:y box) 15 #x9bf1c9 codes))))
  (ui:paint paint (ui:label 'codes codes)))

(define (view page area)
  (let* ([width (l:width area)] [w (max 1 (min 460 (- width 32)))]
         [top (max 8 (* .3 (- (l:height area) 280)))])
    (ui:stack 'root 'center 'start
      (ui:offset 0 top
        (ui:size w 160
          (ui:column 'input 8 'center
            (ui:type-style 'title (ui:label 'title "Characters"))
            (ui:field 'text "Text to inspect" (page-text page) (lambda (s) (list 'edit s)))
            (ui:button 'clear "Clear" '(edit "")))))
      (ui:slide (page-ready? page)
        [0 (+ top 164) (m:tween .22 'ease-out)]
        [width (+ top 164) (m:tween .15 'ease-in)]
        (ui:size w 80
          (ui:column 'result 8 'start
            (ui:type-style 'caption (ui:label 'count (page-summary page)))
            (ui:size w 32 (code-line page))))))))

(ui:run-sized initial update view)
