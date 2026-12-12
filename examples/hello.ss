(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi canvas) c:)
        (prefix (moi layout) l:) (demo model))

(define night #x111b25)
(define panel #x1e2e3c)
(define mint #x9bf1c9)
(define frost #xeff8f6)
(define slate #xa5bbca)
(define amber #xffbf72)
(define sky #x86cdf6)
(define accent (c:linear-gradient 'horizontal mint #x75decf))

(define (cx box) (+ (l:x box) (/ (l:width box) 2)))
(define (cy box) (+ (l:y box) (/ (l:height box) 2)))
(define (caption x y size color text)
  (let ([b (c:measure-text size text)])
    (c:label (- x (/ (l:width b) 2)) (- y (/ (l:height b) 2)) size color text)))

(define (header area charge)
  (let* ([left (+ (l:x area) 4)] [y (cy area)]
         [right (- (+ (l:x area) (l:width area)) 6)]
         [percent (if charge (format "~a%" charge) "—")])
    (caption (+ left 22) y 26 mint "moi")
    (caption (- right 52) y 14 slate percent)
    (c:rounded-rect (l:bounds (- right 26) (- y 7) 24 14) 4 slate)
    (c:rounded-rect (l:bounds (- right 24) (- y 5) 20 10) 2 night)
    (c:rounded-rect (l:bounds right (- y 3) 2 6) 1 slate)
    (when charge
      (c:rounded-rect (l:bounds (- right 23) (- y 4) (* .18 charge) 8) 2 mint))))

(define (sparkle x y r color)
  (c:translate x y (lambda ()
    (c:scale r r (lambda ()
      (c:fill-path '((0 -1) (.25 -.25) (1 0) (.25 .25)
                     (0 1) (-.25 .25) (-1 0) (-.25 -.25)) color))))))

(define (greet state pressed?)
  (define raised? (or pressed? (model-raised? state)))
  (define taps (model-taps state))
  (c:image "moi.png" (l:bounds -96 (if raised? -206 -188) 192 192))
  (c:rounded-rect (l:bounds -54 -19 108 6) 3 panel)
  (sparkle -104 -122 11 mint)
  (sparkle 95 -149 7 amber)
  (sparkle 107 -65 12 sky)
  (sparkle -98 -48 5 amber)
  (caption 0 26 29 frost "Hello from")
  (caption 0 64 34 mint "Chez Scheme!")
  (c:rounded-rect (l:bounds -62 110 124 40) 20 panel)
  (caption 0 130 17 frost (format "Taps   ~a" taps))
  (caption 0 174 14 slate "Tap anywhere to say hello"))

(define (motion reading)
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
    (let ([b (ui:node-bounds node)])
      (c:rounded-rect b 21 amber)
      (c:rounded-rect (l:inset b 2) 19 night))))

(define (tab key title active?)
  (ui:paint
    (lambda (tree node)
      (let ([b (ui:node-bounds node)])
        (focus-ring tree node)
        (let ([fill (cond [(eq? node (ui:pressed tree)) #x70c7a6]
                          [active? accent]
                          [(eq? node (ui:hovered tree)) #x30485c]
                          [else panel])])
          (c:rounded-rect (l:inset b 5) 19 fill))
        (caption (cx b) (cy b) 18
          (if (or active? (eq? node (ui:pressed tree))) night frost) title)))
    (ui:size #f #f (ui:selected active? (ui:button key title (list key))))))

(define (navigation motion?)
  (ui:size #f 66
    (ui:stack 'tabs 'center 'center
      (ui:canvas 'bar (lambda (_ n) (c:rounded-rect (ui:node-bounds n) 24 panel)))
      (ui:row 'options 0 'center
        (tab 'hello "Hello" (not motion?))
        (tab 'motion "Motion" motion?)))))

(define (body state)
  (define sample (model-reading state))
  (define (draw tree node)
    (let* ([area (ui:node-bounds node)]
           [factor (min 1 (/ (l:width area) 306) (/ (l:height area) 422))])
      (focus-ring tree node)
      (c:translate (cx area) (cy area) (lambda ()
        (c:scale factor factor (lambda ()
          (if (model-motion? state)
              (motion sample)
              (greet state (eq? node (ui:pressed tree))))))))))
  (ui:paint draw
    (ui:size #f #f
      (if (model-motion? state)
          (ui:label 'readings
            (if sample
                (apply format "Acceleration in meters per second squared. X ~,2f Y ~,2f Z ~,2f"
                       (vector->list sample))
                "No accelerometer"))
          (ui:button 'greeting
            (format "Say hello to Chez Scheme. Taps ~a" (model-taps state)) '(tap))))))

(define (view state)
  (define charge (model-charge state))
  (ui:inset 'page 20
    (ui:stack 'frame 'center 'center
      (ui:size (l:flex 1 0 480) #f
        (ui:column 'content 0 'center
          (ui:paint
            (lambda (_ n) (header (ui:node-bounds n) charge))
            (ui:size #f 44 (ui:label 'battery
              (if charge (format "moi. Battery ~a percent" charge) "moi. Battery unavailable"))))
          (body state)
          (navigation (model-motion? state)))))))

(ui:run initial update view)
