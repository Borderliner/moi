(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi canvas) c:)
        (prefix (moi theme) t:) (prefix (moi layout) l:) (demo model))

(define (palette key)
  (case key [(day) t:day] [(contrast) t:high-contrast] [else t:night]))
(define (cx box) (+ (l:x box) (/ (l:width box) 2)))
(define (cy box) (+ (l:y box) (/ (l:height box) 2)))
(define (caption x y size color text)
  (let ([b (c:measure-text size text)])
    (c:label (- x (/ (l:width b) 2)) (- y (/ (l:height b) 2)) size color text)))

(define (header area charge theme)
  (define mint (t:color theme 'accent))
  (define slate (t:color theme 'muted))
  (define night (t:color theme 'background))
  (let* ([left (+ (l:x area) 4)] [y (cy area)]
         [right (- (+ (l:x area) (l:width area)) 6)]
         [percent (if charge (format "~a%" charge) "—")])
    (caption (+ left 22) y (t:type-size theme 'title) mint "moi")
    (caption (- right 52) y (t:type-size theme 'caption) slate percent)
    (c:rounded-rect (l:bounds (- right 26) (- y 7) 24 14) 4 slate)
    (c:rounded-rect (l:bounds (- right 24) (- y 5) 20 10) 2 night)
    (c:rounded-rect (l:bounds right (- y 3) 2 6) 1 slate)
    (when charge
      (c:rounded-rect (l:bounds (- right 23) (- y 4) (* .18 charge) 8) 2 mint))))

(define (theme-button key)
  (define title (case key [(day) "Day"] [(contrast) "Contrast"] [else "Night"]))
  (define next (case key [(day) "High Contrast"] [(contrast) "Night"] [else "Day"]))
  (define (draw tree node)
    (define theme (ui:node-theme node))
    (define (color key) (t:color theme key))
    (let* ([b (ui:node-bounds node)] [x (cx b)] [y (cy b)]
           [wide? (eq? key 'contrast)] [icon (- x (if wide? 30 22))]
           [fill (color (cond [(eq? node (ui:pressed tree)) 'pressed]
                              [(eq? node (ui:hovered tree)) 'hover] [else 'control]))])
      (when (eq? node (ui:focused tree)) (c:rounded-rect b 22 (color 'focus)))
      (c:rounded-rect (l:inset b 3) 19 fill)
      (c:rounded-rect (l:bounds (- icon 7) (- y 7) 14 14) 7 (color 'accent))
      (case key
        [(night) (c:rounded-rect (l:bounds (- icon 2) (- y 9) 12 12) 6 fill)]
        [(contrast) (c:clip (l:bounds icon (- y 7) 7 14)
                      (lambda () (c:rounded-rect (l:bounds (- icon 6) (- y 6) 12 12)
                                                  6 (color 'background))))]
        [else (c:rounded-rect (l:bounds (- icon 4) (- y 4) 8 8) 4 fill)])
      (caption (+ x 10) y (t:type-size theme 'caption) (color 'text) title)))
  (ui:paint draw (ui:size 108 44
    (ui:button 'theme (format "~a theme. Switch to ~a" title next) '(theme)))))

(define (sparkle x y r color)
  (c:translate x y (lambda ()
    (c:scale r r (lambda ()
      (c:fill-path '((0 -1) (.25 -.25) (1 0) (.25 .25)
                     (0 1) (-.25 .25) (-1 0) (-.25 -.25)) color))))))

(define (greet state node)
  (define theme (ui:node-theme node))
  (define (color key) (t:color theme key))
  (define mint (color 'accent))
  (define slate (color 'muted))
  (define panel (color 'surface))
  (define amber (color 'focus))
  (define sky (color 'info))
  (define frost (color 'text))
  (define taps (model-taps state))
  (define x (ui:animated node 'x))
  (define lift (ui:animated node 'lift))
  (define radius (max 30 (- 54 (* .45 lift))))
  (if (eq? theme t:night)
      (c:image "moi.png" (l:bounds (- x 96) (- -188 lift) 192 192))
      (c:image "moi.png" (l:bounds (- x 69) (- -172 lift) 138 138)))
  (c:rounded-rect (l:bounds (- (* .4 x) radius) -19 (* 2 radius) 6) 3
                  (if (eq? theme t:night) panel (color 'pressed)))
  (c:translate (* .55 x) (* -.4 lift) (lambda ()
    (sparkle -104 -122 (+ 11 (* .1 lift)) mint)
    (sparkle 95 -149 7 amber)
    (sparkle 107 -65 (+ 12 (* .12 lift)) sky)
    (sparkle -98 -48 5 amber)))
  (caption 0 26 29 frost "Hello from")
  (caption 0 64 (t:type-size theme 'display) mint "Chez Scheme!")
  (c:rounded-rect (l:bounds -62 110 124 40) 20 panel)
  (caption 0 130 (t:type-size theme 'control) frost (format "Taps   ~a" taps))
  (caption 0 174 (t:type-size theme 'caption) slate "Tap to say hello  ·  Drag to play"))

(define (motion reading theme)
  (define (color key) (t:color theme key))
  (define mint (color 'accent))
  (define slate (color 'muted))
  (define panel (color 'surface))
  (define amber (color 'focus))
  (define sky (color 'info))
  (define frost (color 'text))
  (define night (color 'background))
  (caption 0 -162 32 frost "Motion")
  (caption 0 -119 15 slate "Acceleration  ·  m/s²")
  (if reading
      (do ([i 0 (+ i 1)]) ((= i 3))
        (let* ([v (vector-ref reading i)]
               [y (+ -62 (* 92 i))]
               [amount (max -125 (min 125 (* 12 v)))]
               [color (vector-ref (vector mint amber sky) i)]
               [value (format "~,2f" v)])
          (c:rounded-rect (l:bounds -145 (- y 24) 290 78) 18 panel)
          (caption -116 y 18 color (vector-ref '#("X" "Y" "Z") i))
          (caption 95 y 18 frost value)
          (c:rounded-rect (l:bounds -125 (+ y 23) 250 7) 4 night)
          (c:rounded-rect (l:bounds (min 0 amount) (+ y 23) (abs amount) 7) 4 color)
          (c:rectangle (l:bounds -1 (+ y 19) 2 15) slate)))
      (begin (caption 0 0 20 amber "No accelerometer")
             (caption 0 36 15 slate "Unavailable on this device"))))

(define (focus-ring tree node)
  (when (eq? node (ui:focused tree))
    (let* ([b (ui:node-bounds node)] [theme (ui:node-theme node)]
           [r (t:radius theme 'panel)])
      (c:rounded-rect b r (t:color theme 'focus))
      (c:rounded-rect (l:inset b 2) (max 0 (- r 2)) (t:color theme 'background)))))

(define (tab key title active?)
  (ui:paint
    (lambda (tree node)
      (let* ([b (ui:node-bounds node)] [theme (ui:node-theme node)]
             [frost (t:color theme 'text)])
        (when (or (eq? node (ui:pressed tree)) (eq? node (ui:hovered tree)))
          (c:opacity (if (eq? node (ui:pressed tree)) .16 .07)
            (lambda () (c:rounded-rect (l:inset b 5) 19 frost))))
        (when (eq? node (ui:focused tree))
          (c:rounded-rect (l:bounds (- (cx b) 16) (+ (cy b) 17) 32 3) 1.5
            (t:color theme (if active? 'on-accent 'focus))))))
    (ui:size #f #f (ui:selected active? (ui:button key title (list key))))))

(define (navigation motion?)
  ;; The same two captions appear under the moving highlight, clipped to
  ;; its current bounds. The semantic buttons stay in their original slots.
  (define (captions b color)
    (let ([quarter (/ (l:width b) 4)])
      (caption (- (cx b) quarter) (cy b) 18 color "Hello")
      (caption (+ (cx b) quarter) (cy b) 18 color "Motion")))
  (define (background _ node)
    (captions (ui:node-bounds node) (t:color (ui:node-theme node) 'text)))
  (define (highlight tree node)
    (let* ([b (ui:node-bounds node)] [theme (ui:node-theme node)]
           [accent (c:linear-gradient 'horizontal (t:color theme 'accent)
                                                   (t:color theme 'accent-pressed))]
           [bar (find (lambda (n) (eq? (ui:node-key n) 'bar)) (ui:nodes tree))])
      (c:rounded-rect (l:inset b 5) (max 0 (- (t:radius theme 'panel) 5)) accent)
      (c:clip (l:inset b 5) (lambda () (captions (ui:node-bounds bar) (t:color theme 'on-accent))))))
  (define pill (ui:transition 'move (ui:canvas 'pill highlight)))
  (define gap (ui:spacer 'gap))
  (ui:size #f 66
    (ui:surface 'nav 'glass 0
      (ui:stack 'tabs 'center 'center
        (ui:canvas 'bar background)
        (ui:row 'selection 0 'center (if motion? gap pill) (if motion? pill gap))
        (ui:row 'options 0 'center
          (tab 'hello "Hello" (not motion?))
          (tab 'motion "Motion" motion?))))))

(define (mascot state)
  (define drag (model-drag state))
  (define bounce (and (not drag) 'bounce))
  (define x (if drag (max -48 (min 48 (car drag))) 0))
  (define lift (cond [drag (max -12 (min 32 (- (cdr drag))))]
                     [(model-raised? state) 22] [else 0]))
  (ui:gestures (lambda (event) (and (memq (car event) '(drag drag-end cancel)) event))
    (ui:animate 'x x bounce
      (ui:animate 'lift lift bounce
        (ui:button 'greeting
          (format "Say hello to Chez Scheme. Taps ~a" (model-taps state)) '(tap))))))

(define (body state)
  (define sample (model-reading state))
  (define (draw tree node)
    (let* ([area (ui:node-bounds node)]
           [factor (min 1 (/ (l:width area) 306) (/ (l:height area) 422))])
      (focus-ring tree node)
      (c:translate (cx area) (cy area) (lambda ()
        (c:scale factor factor (lambda ()
          (if (model-motion? state)
              (motion sample (ui:node-theme node))
              (greet state node))))))))
  (ui:paint draw
    (ui:size #f #f
      (if (model-motion? state)
          (ui:label 'readings
            (if sample
                (apply format "Acceleration in meters per second squared. X ~,2f Y ~,2f Z ~,2f"
                       (vector->list sample))
                "No accelerometer"))
          (mascot state)))))

(define (view state)
  (define charge (model-charge state))
  (ui:themed (palette (model-theme state))
    (ui:inset 'page 'xl
      (ui:stack 'frame 'center 'center
        (ui:size (l:flex 1 0 480) #f
          (ui:column 'content 0 'center
            (ui:size #f 44
              (ui:stack 'header 'center 'center
                (ui:paint
                  (lambda (_ n) (header (ui:node-bounds n) charge (ui:node-theme n)))
                  (ui:size #f #f (ui:label 'battery
                    (if charge (format "moi. Battery ~a percent" charge) "moi. Battery unavailable"))))
                (theme-button (model-theme state))))
            (body state)
            (navigation (model-motion? state))))))))

(ui:run initial update view)
