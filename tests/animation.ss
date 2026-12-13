(import (chezscheme) (prefix (moi) moi:) (prefix (moi ui) ui:)
        (prefix (moi layout) l:) (prefix (moi motion) m:) (prefix (moi canvas) c:)
        (prefix (moi storage) storage:) (prefix (moi private shaping) shape:))

;; Observe real render passes. The middle frames must arrive without model
;; invalidations, and a forced reduction must finish the return trip.
(define builds 0)
(define middle 0)
(define reached? #f)
(define done? #f)
(define uploads (foreign-procedure "moi_texture_uploads" () unsigned-64))

;; The labels in a date picker and the planner behind it share the same
;; small working set. Scanning them twice must not rasterize them twice.
(define (check-label-cache)
  (define (scan)
    (do ([i 0 (+ i 1)]) ((= i 88))
      (c:measure-text 10 (number->string i))))
  (scan)
  (let ([first (uploads)])
    (scan)
    (assert (= first (uploads)))))

(define (check-shaped-lines)
  (for-each
    (lambda (text)
      (let ([line (shape:shape-line text 18 #f)] [size (c:measure-text 18 text)])
        (assert (< (abs (- (l:width size) (shape:width line))) .01))
        (assert (< (abs (- (l:height size) (shape:height line))) .01))
        (assert (> (shape:leading line 0) (shape:trailing line 0)))))
    '("سلام دنیا" "مرحبا" "فارسی 123"))
  (let ([line (shape:shape-line "A😀B سلام" 18 #f)])
    (assert (< (shape:leading line 0) (shape:leading line 2) (shape:leading line 4)))
    (assert (> (shape:leading line 4) (shape:trailing line 7))))
  (moi:log-line "PASS Persian and Arabic shaping, mixed directions and UTF-16 offsets"))

(define (update stage event)
  (case (car event)
    [(start)
     (check-label-cache)
     (check-shaped-lines)
     (assert (guard (e [else #t]) (ui:system-bars! 'invalid #f) #f))
     (assert (guard (e [else #t]) (storage:preferences-directory "../bad") #f))
     (assert (file-directory? (storage:preferences-directory "test-ui")))
     (moi:with-effects stage (moi:after 'go .25))]
    [(timer)
     (case (cadr event)
       [(go) (moi:with-effects 'forward (moi:after 'back 1.5))]
       [(back)
        (assert reached?)
        (ui:reduce-motion? #t)
        'back])]
    [else stage]))

(define (view stage viewport safe)
  (define (draw tree node)
    (let* ([b (ui:node-bounds node)] [x (ui:animated node 'distance)]
           [parent (ui:node-bounds (car (ui:nodes tree)))])
      (assert (= 0 (l:x parent) (l:y parent)))
      (assert (= (l:width parent) (l:width viewport)))
      (assert (= (l:height parent) (l:height viewport)))
      (assert (< (abs (- (l:x b) (l:x parent) x)) .001))
      (c:rounded-rect b 10 #x9bf1c9)
      (case stage
        [(forward)
         (when (< 0 x 100) (set! middle (+ 1 middle)))
         (when (= x 100)
           (assert (or (ui:reduced-motion? tree) (> middle 0)))
           (set! reached? #t))]
        [(back)
         (assert (and (= x 0) (= builds 3) (ui:reduced-motion? tree)
                      (not (ui:animating? tree))))
         (unless done?
           (set! done? #t)
           (moi:log-line (format "PASS motion host, ~a intermediate frames, reduced return" middle)))])))
  (define goal (if (eq? stage 'forward) 100 0))
  (define curve (m:tween .75))
  (assert (<= 0 (l:width safe) (l:width viewport)))
  (assert (<= 0 (l:height safe) (l:height viewport)))
  (ui:system-bars! (eq? stage 'forward) #t)
  (set! builds (+ 1 builds))
  (ui:stack 'root 'start 'center
    (ui:offset 0 (l:height viewport)
      (ui:canvas 'outside (lambda (tree node) (error 'viewport "painted offscreen"))))
    (ui:transition curve
      (ui:offset goal 0
        (ui:animate 'distance goal curve (ui:size 40 40 (ui:canvas 'sample draw)))))))

(ui:run-viewport 'ready update view)
