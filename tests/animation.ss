(import (chezscheme) (moi syntax) (moi fields) (prefix (moi) moi:) (prefix (moi ui) ui:)
        (prefix (moi layout) l:) (prefix (moi motion) m:) (prefix (moi canvas) c:)
        (prefix (moi storage) storage:) (prefix (moi private shaping) shape:)
        (prefix (moi private field) f:) (prefix (moi async) a:) (prefix (moi reactive) r:))

;; Same small reducer in both styles, compiled by each native target.
(moi:define-model counter [count 0])
(define (step s msg)
  (moi:event-case msg
    [(add n) (counter-update s [count (+ (counter-count s) n)])]
    [else s]))
(defmodel Counter [count 0])
(defevent advance [s msg]
  [(add n)
   (bind ([(fields Counter count) s])
     (Counter-update s [count (+ count n)]))]
  [else s])
(defn replay "Apply a stream of events." case
  [(s) s]
  [(s msg & more) (apply replay (advance s msg) more)])
(defview result [s] (ui:label 'value (-> s Counter-count number->string)))
(define (check-syntax)
  (let* ([messages '((add 4) (add 3 2) (skip) (add 1))]
         [a (fold-left step (make-counter) messages)]
         [b (apply replay (make-Counter) messages)]
         [tree (ui:make-tree)])
    (assert (equal? (doc replay) "Apply a stream of events."))
    (assert (= 5 (counter-count a) (Counter-count b) (field-ref a 'count)
                 (field-ref b 'count) ((fn [(fields Counter [count as n])] n) b)))
    (let ([car #f] [tmp #f] [Counter-count #f])
      (assert (= 5 ((fn [(list (vector (fields Counter count)))] count)
                    (list (vector b))))))
    (ui:reconcile! tree (result b) (l:bounds 0 0 60 40))
    (assert (eq? 'value (ui:node-key (car (ui:nodes tree)))))
    (moi:log-line "PASS standard and opt-in syntax agree")))

;; Observe real render passes. The middle frames must arrive without model
;; invalidations, and a forced reduction must finish the return trip.
(define owner (get-thread-id))
(define worker-done? (r:signal #f 'worker-done))
(define observations '())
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

(define (check-field)
  (define tree (ui:make-tree))
  (define (mount value)
    (ui:reconcile! tree
      (ui:autofocus (ui:text-area 'note "Note" value list)) (l:bounds 0 0 154 126)))
  (define (draw) (ui:default-paint tree (ui:focused tree)))
  (define (point)
    (let-values ([(b caret) (f:keyboard-area tree (ui:focused tree))])
      (cons (+ caret (l:x b)) (+ (l:y b) (/ (l:height b) 2)))))
  (define (check-at index)
    (ui:input! tree (list 'place index))
    (let ([p (point)])
      (assert (= index (f:hit tree (ui:focused tree) (car p) (cdr p) #f)))
      p))
  (mount "")
  (assert (equal? (ui:input! tree '(text "سلام")) '("سلام")))
  (mount "سلام")
  (assert (> (car (check-at 0)) (car (check-at 4))))
  (assert (= 3 (f:move tree (ui:focused tree) 'right)))
  (assert (equal? (ui:input! tree '(paste "\nمرحبا")) '("سلام\nمرحبا")))
  (mount "سلام\nمرحبا")
  (assert (< (cdr (check-at 0)) (cdr (check-at 5))))
  (assert (= 0 (f:move tree (ui:focused tree) 'up)))
  (ui:input! tree '(select 1 8))
  (draw)
  (mount "A👨🏾‍💻B a paragraph that should wrap")
  (assert (< (car (check-at 1)) (car (check-at 5))))
  (assert (< (cdr (check-at 1)) (cdr (check-at 23))))
  (draw)
  (mount "aاب")
  (assert (< (car (check-at 1)) (car (check-at 2)) (car (check-at 3))))
  (ui:input! tree '(key select-all))
  (f:paint-menu tree 'copy)
  (mount (make-string 240 #\x))
  (check-at 240)
  (draw)
  (moi:log-line "PASS native caret placement, Persian and Arabic input, selection and soft wrapping"))

;; Exercise the public bindings in the compiled application on each ABI.
(define (check-slide)
  (define tree (ui:make-tree))
  (define curve (m:tween 1 'linear))
  (define (mount open?)
    (ui:reconcile! tree
      (ui:stack 'screen 'start 'start
        (ui:slide open? [0 40 curve] [0 320 curve]
          (ui:size 140 40 (ui:button 'action "Action" '(activate)))))
      (l:bounds 0 0 240 320)))
  (define (top) (l:y (ui:node-bounds (cadr (ui:nodes tree)))))
  (mount #t)
  (assert (= 320 (top)))
  (ui:advance! tree .5)
  (assert (= 180 (top)))
  (ui:input! tree '(key tab))
  (assert (equal? '(activate) (ui:input! tree '(key space))))
  (mount #f)
  (assert (and (= 180 (top)) (not (ui:focused tree)) (null? (ui:semantics tree))))
  (assert (not (ui:input! tree '(key space))))
  (ui:advance! tree .5)
  (mount #t)
  (assert (= 250 (top)))
  (ui:set-reduced-motion! tree #t)
  (assert (and (= 40 (top)) (not (ui:animating? tree))))
  (mount #f)
  (assert (and (= 320 (top)) (not (ui:animating? tree))))
  (moi:log-line "PASS interrupted slides, reduced motion and keyboard isolation"))

(define (update stage event)
  (case (car event)
    [(start)
     (check-syntax)
     (check-slide)
     (check-label-cache)
     (check-shaped-lines)
     (assert (guard (e [else #t]) (ui:system-bars! 'invalid #f) #f))
     (assert (guard (e [else #t]) (storage:preferences-directory "../bad") #f))
     (assert (file-directory? (storage:preferences-directory "test-ui")))
     (moi:extend-effects [next (moi:with-effects stage (moi:after 'go .25))]
       (moi:with-effects next
         (a:perform-when (eq? next 'ready) ['background 5] (report stopped?)
           (report 'started)
           (sleep (make-time 'time-duration 450000000 0))
           (get-thread-id))))]
    [(worker)
     (assert (= owner (get-thread-id)))
     (when (eq? (caddr event) 'done)
       (assert (not (= owner (cadddr event))))
       (r:set-value! worker-done? #t))
     stage]
    [(timer)
     (case (cadr event)
       [(go) (moi:with-effects 'forward (moi:after 'back 1.5))]
       [(back)
        (assert (and reached? (r:get worker-done?) (equal? observations '(#t #f))))
        (moi:log-line "PASS worker result rebuilt one memoized child during animation")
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
      (assert (not (ui:marquee 'fits -1)))
      (let ([offset (ui:marquee 'title 120)])
        (assert (if (ui:reduced-motion? tree) (not offset) (<= 0 offset 120))))
      (when (eq? stage 'ready) (check-field))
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
    (ui:memo 'probe '()
      (lambda ()
        (set! observations (cons (r:get worker-done?) observations))
        (ui:spacer 'slot)))
    (ui:offset 0 (l:height viewport)
      (ui:canvas 'outside (lambda (tree node) (error 'viewport "painted offscreen"))))
    (ui:transition curve
      (ui:offset goal 0
        (ui:animate 'distance goal curve (ui:size 40 40 (ui:canvas 'sample draw)))))))

(ui:run-viewport 'ready update view)
