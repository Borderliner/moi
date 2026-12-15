(library (moi private field)
  (export paint-field keyboard-area hit move action paint-menu)
  (import (chezscheme) (moi container tree)
          (prefix (moi private editor) e:) (prefix (moi private shaping) s:)
          (prefix (moi text) txt:) (prefix (moi theme) t:)
          (prefix (moi canvas) c:) (prefix (moi layout) l:))

  ;; Each row has visual caret stops and logical highlight spans. Run
  ;; boundaries can place adjacent characters on opposite sides of a word.
  (define-record-type line (fields start end text width height rtl? stops spans))
  (define (make-row offset text size direction shape)
    (define len (string-length text))
    (define base-rtl? (eq? 'rtl (txt:text-direction text)))
    (define rtl? (if (eq? direction 'auto) base-rtl? (eq? direction 'rtl)))
    (define (stop<? a b) (if (= (cdr a) (cdr b)) (< (car a) (car b)) (< (cdr a) (cdr b))))
    (let loop ([indices (txt:grapheme-breaks text)] [stops '()] [spans '()] [prior 0])
      (let* ([i (car indices)] [at (+ offset i)])
        (if (null? (cdr indices))
            (make-line offset at text (if shape (s:width shape) 0) (if shape (s:height shape) (* size 1.5))
                       rtl? (let ([edge (fold-left
                               (lambda (outer span)
                                 (if base-rtl? (min outer (cadr span)) (max outer (+ (cadr span) (caddr span)))))
                               prior spans)])
                         (list-sort stop<? (cons (cons at edge) stops))) spans)
            (let* ([j (cadr indices)] [x (s:leading shape i)] [y (s:trailing shape (- j 1))]
                   [edge (if (or (zero? i) (eq? base-rtl? (> x y))) x prior)])
              (loop (cdr indices) (cons (cons at edge) stops)
                    (cons (list at (min x y) (abs (- y x))) spans) y))))))

  ;; Bound native layout work for a long paragraph. Probe a run, fit the
  ;; last full grapheme by width, and prefer wrapping after whitespace.
  (define (wrap text offset size font direction limit)
    (define breaks (list->vector (txt:grapheme-breaks text)))
    (define end (- (vector-length breaks) 1))
    (define (at i) (vector-ref breaks i))
    (define (segment i j) (substring text (at i) (at j)))
    (define (fit i high)
      (let loop ([low (+ i 1)] [high high])
        (let* ([mid (div (+ high low 1) 2)] [part (segment i mid)]
               [shape (and (<= (string-length part) 8192) (s:shape-line part size font))])
          (cond [(= high low) mid]
                [(and shape (<= (s:width shape) limit))
                 (if (= mid high) high (loop mid high))]
                [else (loop low (- mid 1))]))))
    (define (word i bound)
      (let loop ([j bound])
        (cond [(= j i) bound]
              [(char-whitespace? (string-ref text (- (at j) 1))) j]
              [else (loop (- j 1))])))
    (let loop ([i 0] [out '()])
      (let* ([a (at i)]
             [high (let scan ([j i])
                     (if (or (= j end) (= j (+ i 128)) (char=? (string-ref text (at j)) #\newline))
                         j (scan (+ j 1))))]
             [part (segment i high)]
             [shape (and (< i high) (<= (string-length part) 8192) (s:shape-line part size font))]
             [j (if (or (= i high) (and shape (<= (s:width shape) limit))) high (word i (fit i high)))]
             [s (if (= high j) part (segment i j))]
             [s (if (> (string-length s) 8192) "\xFFFD;" s)]
             [row (make-row (+ offset a) s size direction
                           (cond [(= i j) #f] [(and (= high j) shape) shape]
                                 [else (s:shape-line s size font)]))]
             [rows (cons row out)])
        (cond [(= j end) (list->vector (reverse rows))]
              [(char=? (string-ref text (at j)) #\newline) (loop (+ j 1) rows)]
              [else (loop j rows)]))))

  ;; Only display strings (including the mask for secrets) enter the cache.
  (define cache '())
  (define (lines text at n size font width)
    (define scale (c:display-scale))
    (define multi? (node-multiline? n))
    (define dir (node-direction n))
    (define key (list text size font width scale multi? dir))
    (define (slice)
      ;; Very long single lines use a moving window below the texture limit.
      (let* ([breaks (txt:grapheme-breaks text)]
             [i (length (filter (lambda (k) (< k at)) breaks))]
             [len (- (length breaks) 1)])
        (let loop ([span 60])
          (let* ([a (list-ref breaks (max 0 (- i span)))] [b (list-ref breaks (min len (+ i span)))]
                 [part (substring text a b)]
                 [shape (and (<= (string-length part) 8192) (s:shape-line part size font))])
            (cond [(and shape (< (* scale (s:width shape)) 8000)
                        (< (* scale scale (s:width shape) (s:height shape)) 2000000))
                   (vector (make-row a part size dir shape))]
                  [(> span 1) (loop (div span 2))]
                  [else (vector (make-row at "" size dir #f))])))))
    (let* ([item (assoc key cache)] [len (string-length text)])
      (cond [item (cdr item)]
            [(and (not multi?) (> len 120)) (slice)]
            [else
             (let* ([shape (and (not multi?) (> len 0) (s:shape-line text size font))]
                    [result (cond [multi? (wrap text 0 size font dir (min (/ 8000 scale) width))]
                                  [(and shape (or (> (* scale (s:width shape)) 8000)
                                                  (> (* scale scale (s:width shape) (s:height shape)) 2000000))) #f]
                                  [else (vector (make-row 0 text size dir shape))])])
               (if (not result) (slice)
                   (begin
                     (when (>= (length cache) 8) (set! cache (reverse (cdr (reverse cache)))))
                     (set! cache (cons (cons key result) cache))
                     result)))])))

  (define-record-type view (fields box rows step top row left x at range))
  (define (row-index rows at)
    (let loop ([i 0])
      (if (or (= (+ i 1) (vector-length rows)) (> (line-start (vector-ref rows (+ i 1))) at))
          i (loop (+ i 1)))))
  (define (coord row at)
    (let ([entry (assv at (line-stops row))])
      (if entry (cdr entry) 0)))
  ;; Keep the visible lines steady while the caret stays in view.
  ;; A weak key lets the viewport go when the tree is unmounted.
  (define scrolls (make-weak-eq-hashtable))
  (define (scroll-top tree n index step count height)
    (let* ([previous (hashtable-ref scrolls tree #f)]
           [prior (if (and previous (= (car previous) (node-id n))) (cdr previous) 0)]
           [limit (max 0 (- (* step count) height))]
           [lo (max 0 (- (* step (+ index 1)) height))]
           [offset (min limit (* index step) (max prior lo))])
      (hashtable-set! scrolls tree (cons (node-id n) offset))
      offset))
  (define (layout tree n)
    (define theme (node-theme n))
    (define size (t:type-size theme (node-type n)))
    (define edge (+ (t:space theme 'ring) 1))
    (define pad (max edge (t:space theme 'md)))
    (define error-height (if (node-error n) (ceiling (* 1.6 (t:type-size theme 'caption))) 0))
    (define b (l:inset (node-bounds n) pad edge pad (+ edge error-height)))
    (define ed (and (eq? n (focused tree)) (tree-editor tree)))
    (define text (if ed (e:display-text ed) (node-value n)))
    (define range (and ed (e:selection ed)))
    (define ime (if ed (composition tree) ""))
    (define at (cond [(not ed) 0]
                     [(string=? ime "") (e:displayed-index ed (cursor tree))]
                     [else (min (string-length text)
                                (+ (e:displayed-index ed (car range)) (string-length ime)))]))
    (define rows (lines text at n size (t:font theme) (max 1 (- (l:width b) 3))))
    (define index (row-index rows at))
    (define step (max (* size 1.55) (line-height (vector-ref rows index))))
    (define top (+ (l:y b) (if (node-multiline? n)
                               (if ed (- (scroll-top tree n index step (vector-length rows) (l:height b))) 0)
                               (/ (- (l:height b) step) 2))))
    (define (left row)
      (let* ([extra (- (l:width b) (line-width row) 2)]
             [align (if (line-rtl? row) extra 0)]
             [x (+ (coord row at) align)])
        (+ (l:x b) align
           (if ed (- (min (- (l:width b) 2) (max 0 x)) x) 0))))
    (let ([row (vector-ref rows index)])
      (make-view b rows step top index left (+ (left row) (coord row at)) at
        (and range (string=? ime "") (< (car range) (cdr range))
             (cons (e:displayed-index ed (car range)) (e:displayed-index ed (cdr range)))))))
  (define (row-y v index) (+ (view-top v) (* index (view-step v))))
  (define (keyboard-area tree n)
    (let* ([v (layout tree n)] [b (view-box v)])
      (values (l:bounds (l:x b) (max (l:y b) (row-y v (view-row v)))
                        (l:width b) (min (view-step v) (l:height b)))
              (- (view-x v) (l:x b)))))

  (define (nearest v row x)
    (define local (- x ((view-left v) row)))
    (define (dist p) (abs (- (cdr p) local)))
    (let ([xs (line-stops row)])
      (car (fold-left (lambda (a b) (if (< (dist b) (dist a)) b a)) (car xs) (cdr xs)))))
  (define (logical tree i)
    (let ([ed (tree-editor tree)])
      (if (e:secret? ed)
          (let ([xs (txt:grapheme-breaks (e:value ed))]) (list-ref xs (min i (- (length xs) 1))))
          (min i (string-length (e:value ed))))))
  (define (handle v at proc)
    (let* ([rows (view-rows v)] [i (row-index rows at)] [row (vector-ref rows i)]
           [y (row-y v i)] [bottom (+ (l:y (view-box v)) (l:height (view-box v)))])
      (and (<= (line-start row) at (line-end row)) (< y bottom) (>= y (l:y (view-box v)))
           (proc (+ ((view-left v) row) (coord row at)) (min (- bottom 5) (+ y (view-step v) -3))))))
  (define (hit tree n x y handles?)
    (define v (layout tree n))
    (define r (view-range v))
    (define rows (view-rows v))
    (define (grab a b)
      (handle v a (lambda (hx hy)
                    (and (<= (abs (- hx x)) 12) (<= (abs (- hy y)) 11)
                         (cons (logical tree a) (logical tree b))))))
    (let* ([i (min (- (vector-length rows) 1) (max 0 (exact (floor (/ (- y (view-top v)) (view-step v))))))]
           [at (nearest v (vector-ref rows i) x)])
      (or (and handles? r (or (grab (car r) (cdr r)) (grab (cdr r) (car r))))
          (logical tree at))))
  (define (move tree n key)
    (define v (layout tree n))
    (define i (view-row v))
    (define rows (view-rows v))
    (define row (vector-ref rows i))
    (define stops (line-stops row))
    (define (other delta)
      (let ([j (+ i delta)])
        (and (<= 0 j (- (vector-length rows) 1)) (vector-ref rows j))))
    (define (horizontal left?)
      (let* ([xs (if left? (reverse stops) stops)] [at (view-at v)]
             [tail (memv at (map car xs))]
             [forward? (eq? left? (line-rtl? row))]
             [adjacent (other (if forward? 1 -1))])
        (cond [(and tail (pair? (cdr tail))) (cadr tail)]
              [adjacent
               (let* ([xs (line-stops adjacent)]
                      [xs (if (eq? forward? (line-rtl? adjacent)) (reverse xs) xs)])
                 (if (and (= at (caar xs)) (pair? (cdr xs))) (caadr xs) (caar xs)))]
              [else #f])))
    (and (string=? (composition tree) "")
         (let ([at (case key
                     [(up down)
                      (let ([next (other (if (eq? key 'up) -1 1))])
                        (and next (nearest v next (view-x v))))]
                     [(left right) (horizontal (eq? key 'left))]
                     [(home) (line-start row)]
                     [(end) (line-end row)])])
           (and at (logical tree at)))))

  ;; A touch menu uses the same edit commands as the keyboard. Never
  ;; inspect the clipboard to decide whether to offer Paste.
  (define (menu tree)
    (define n (focused tree))
    (define theme (node-theme n))
    (define v (layout tree n))
    (define safe (c:safe-area))
    (define left (l:x safe))
    (define top (l:y safe))
    (define row-top (row-y v (view-row v)))
    (define items
      (append (if (selected-text tree) '((copy "Copy") (cut "Cut")) '())
              '((paste "Paste") (select-all "Select all"))
              (if (eq? (node-input-mode n) 'password) '() '((undo "Undo") (redo "Redo")))))
    (define count (length items))
    (define cols (min count (max 1 (exact (floor (/ (l:width safe) 76))))))
    (define w (min 88 (/ (l:width safe) cols)))
    (define h (max 42 (* 2.5 (t:type-size theme 'caption))))
    (define height (* h (ceiling (/ count cols))))
    (define x (+ left (max 0 (min (- (l:width safe) (* cols w)) (- (view-x v) left (* cols w .5))))))
    (define y (if (>= (- row-top height 12) top) (- row-top height 12)
                  (max top (min (+ row-top (view-step v) 12) (+ top (l:height safe) (- height))))))
    (map (lambda (item i) (cons (l:bounds (+ x (* w (mod i cols))) (+ y (* h (div i cols))) w h) item))
         items (iota count)))
  (define (action tree x y)
    (let ([entry (find (lambda (entry) (l:contains? (car entry) x y)) (menu tree))])
      (and entry (cadr entry))))
  (define (paint-menu tree active)
    (define theme (node-theme (focused tree)))
    (define size (t:type-size theme 'caption))
    (define font (t:font theme))
    (for-each
      (lambda (entry)
        (let* ([b (car entry)] [s (caddr entry)] [m (c:measure-text size s font)])
          (c:rounded-rect b 6 (t:color theme 'outline))
          (c:rounded-rect (l:inset b 1) 5 (t:color theme (if (eq? (cadr entry) active) 'pressed 'surface)))
          (c:clip b
            (lambda ()
              (c:label (+ (l:x b) (/ (- (l:width b) (l:width m)) 2))
                       (+ (l:y b) (/ (- (l:height b) (l:height m)) 2))
                       size (t:color theme 'text) s font)))))
      (menu tree)))

  (define (paint-field tree n)
    (define theme (node-theme n))
    (define font (t:font theme))
    (define size (t:type-size theme (node-type n)))
    (define (color key) (t:color theme key))
    (define v (layout tree n))
    (define b (view-box v))
    (define rows (view-rows v))
    (define step (view-step v))
    (define r (view-range v))
    (define (bar x y)
      (let ([h (min (l:height b) step (* 1.3 size))])
        (c:rectangle (l:bounds x (+ y (/ (- step h) 2)) 2 h) (color 'accent))))
    (define (knob x y)
      (c:rounded-rect (l:bounds (- x 5) (- y 5) 10 10) 5 (color 'accent)))
    (define (draw-row i)
      (let* ([row (vector-ref rows i)] [x ((view-left v) row)] [y (row-y v i)]
             [text (line-text row)] [empty? (= (string-length text) 0)])
        (when (and (< y (+ (l:y b) (l:height b))) (> (+ y step) (l:y b)))
          (when r
            (c:opacity .28
              (lambda ()
                (for-each
                  (lambda (span)
                    (when (and (<= (car r) (car span)) (< (car span) (cdr r)) (> (caddr span) 0))
                      (c:rectangle (l:bounds (+ x (cadr span)) y (caddr span) step) (color 'accent))))
                  (line-spans row)))))
          (cond
            [(not empty?) (c:label x (+ y (/ (- step (line-height row)) 2)) size (color 'text) text font)]
            [(and (= 1 (vector-length rows)) (positive? (string-length (node-name n))))
             (let ([m (c:measure-text size (node-name n) font)])
               (c:label (if (line-rtl? row) (- x (l:width m)) x)
                        (+ y (/ (- step (l:height m)) 2)) size (color 'muted) (node-name n) font))]))))
    (c:clip b
      (lambda ()
        (do ([i 0 (+ i 1)]) ((= i (vector-length rows))) (draw-row i))
        (when (eq? n (focused tree))
          (bar (view-x v) (row-y v (view-row v))))))
    (when r
      (handle v (car r) knob)
      (handle v (cdr r) knob))
    (when (node-error n)
      (c:label (l:x b) (+ (l:y b) (l:height b)) (t:type-size theme 'caption)
               (color 'danger) (node-error n) font))))
