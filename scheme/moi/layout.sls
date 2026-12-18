(library (moi layout)
  (export bounds bounds? x y width height inset contains? clamp
          item flex row column stack grid bounds-of hit-test interpolate)
  (import (chezscheme) (moi private instrument))

  (define-record-type (region make-bounds bounds?)
    (fields (immutable left x) (immutable top y)
            (immutable w width) (immutable h height)))
  (define (number-in-range? n)
    (and (real? n) (finite? n)))
  (define (length? n) (and (number-in-range? n) (>= n 0)))
  (define (clamp value low high)
    (unless (<= low high) (assertion-violation 'clamp "reversed bounds" low high))
    (max low (min value high)))
  (define (bounds left top w h)
    (unless (and (number-in-range? left) (number-in-range? top)
                 (length? w) (length? h))
      (error 'bounds "expected finite coordinates and nonnegative dimensions" left top w h))
    (make-bounds left top w h))

  (define inset
    (case-lambda
      [(b pad) (inset b pad pad pad pad)]
      [(b left top right bottom)
       (unless (for-all length? (list left top right bottom))
         (error 'inset "padding must be nonnegative"))
       (bounds (+ (x b) (min left (width b))) (+ (y b) (min top (height b)))
               (max 0 (- (width b) left right)) (max 0 (- (height b) top bottom)))]))
  (define (contains? b px py)
    (and (<= (x b) px) (< px (+ (x b) (width b)))
         (<= (y b) py) (< py (+ (y b) (height b)))))

  (define-record-type (share make-share share?) (fields weight low high))
  (define flex
    (case-lambda
      [(weight) (flex weight 0 #f)]
      [(weight low high)
       (unless (and (length? weight) (> weight 0) (length? low)
                    (or (not high) (and (length? high) (>= high low))))
         (error 'flex "expected positive weight and ordered limits" weight low high))
       (make-share weight low high)]))

  ;; Keys identify siblings across inserts, resizes and reorders.
  (define-record-type (child make-child child?) (fields key width height))
  (define (item key w h)
    (define (dimension n)
      (cond [(not n) (flex 1)]
            [(length? n) (make-share 0 n n)]
            [(share? n) n]
            [else (error 'item "invalid dimension" n)]))
    (unless (or (symbol? key) (string? key) (and (integer? key) (exact? key)))
      (error 'item "use a symbol, string or exact integer key" key))
    (make-child key (dimension w) (dimension h)))

  ;; Keep drawing order separate from key lookup. Reuse the duplicate
  ;; check for wide layouts so resolving each sibling stays linear overall.
  (define-record-type layout (fields entries index))
  (define (place children boxes)
    (let* ([seen (make-hashtable equal-hash equal?)]
           [entries
            (map (lambda (child box)
                   (let ([key (child-key child)])
                     (when (hashtable-contains? seen key)
                       (error 'layout "duplicate sibling key" key))
                     (hashtable-set! seen key box)
                     (cons key box)))
                 children boxes)])
      (make-layout entries (and (> (hashtable-size seen) 16) seen))))
  (define (bounds-of layout key)
    (let ([index (layout-index layout)])
      (if index (hashtable-ref index key #f)
          (let ([entry (assoc key (layout-entries layout))])
            (and entry (cdr entry))))))
  (define (hit-test layout px py)
    (fold-left (lambda (key pair)
                 (if (contains? (cdr pair) px py) (car pair) key))
               #f (layout-entries layout)))

  (define (offset align space)
    (case align
      [(start) 0] [(center) (/ space 2)] [(end) space]
      [else (error 'layout "expected start, center or end" align)]))
  (define (fit size available) (min available (or (share-high size) available)))
  (define (sum values) (fold-left + 0 values))

  ;; Reserve minima, then redistribute excess to remaining flexible items
  ;; whenever one reaches its maximum. Overconstrained minima shrink together.
  (define (allocate sizes space)
    (let* ([minimums (map share-low sizes)] [required (sum minimums)])
      (if (> required space)
          (map (lambda (n) (* n (/ space required))) minimums)
          (let loop ([lengths minimums] [remaining (- space required)])
            (let* ([weights
                    (map (lambda (s n)
                           (if (and (share-high s) (>= n (share-high s)))
                               0 (share-weight s)))
                         sizes lengths)]
                   [total (sum weights)])
              (if (or (zero? total) (<= remaining 0))
                  lengths
                  (let* ([extra (map (lambda (w) (* remaining (/ w total))) weights)]
                         [proposed (map + lengths extra)]
                         [next (map fit sizes proposed)])
                    (if (exists < next proposed)
                        (loop next (- space (sum next)))
                        next))))))))

  (define (linear horizontal? b gap align children)
    (unless (length? gap) (error 'layout "invalid gap" gap))
    (let* ([span ((if horizontal? width height) b)]
           [cross ((if horizontal? height width) b)]
           [gaps (max 0 (- (length children) 1))]
           [spacing (min gap (/ span (max gaps 1)))]
           [sizes (map (if horizontal? child-width child-height) children)]
           [lengths (allocate sizes (max 0 (- span (* gaps spacing))))])
      (place children
        (let loop ([items children] [sizes lengths] [pos 0])
          (if (null? items)
              '()
              (let* ([size (car sizes)]
                     [across (fit ((if horizontal? child-height child-width) (car items)) cross)]
                     [shift (offset align (- cross across))])
                (cons (if horizontal?
                          (bounds (+ (x b) pos) (+ (y b) shift) size across)
                          (bounds (+ (x b) shift) (+ (y b) pos) across size))
                      (loop (cdr items) (cdr sizes) (+ pos size spacing)))))))))
  (define (row b gap align . children) (linear #t b gap align children))
  (define (column b gap align . children) (linear #f b gap align children))
  (define (stack b horizontal vertical . children)
    (place children
      (map (lambda (child)
             (let ([w (fit (child-width child) (width b))]
                   [h (fit (child-height child) (height b))])
               (bounds (+ (x b) (offset horizontal (- (width b) w)))
                       (+ (y b) (offset vertical (- (height b) h))) w h)))
           children)))

  ;; Keep all cells in one sibling list. A column count change only
  ;; changes their positions, preserving keyed editors and transitions.
  (define (grid b columns gap direction . children)
    (unless (and (fixnum? columns) (> columns 0) (length? gap) (memq direction '(ltr rtl auto)))
      (error 'grid "expected positive column count, nonnegative gap and direction"))
    (let* ([rows (max 1 (div (+ (length children) columns -1) columns))]
           [dx (min gap (/ (width b) (max 1 (- columns 1))))]
           [dy (min gap (/ (height b) (max 1 (- rows 1))))]
           ;; Multiplying the capped inexact gap back out can exceed
           ;; the available span by an ulp on either axis.
           [w (/ (max 0 (- (width b) (* dx (- columns 1)))) columns)]
           [h (/ (max 0 (- (height b) (* dy (- rows 1)))) rows)])
      (place children
        (map (lambda (item i)
               (let* ([j (mod i columns)] [col (if (eq? direction 'rtl) (- columns 1 j) j)]
                      [cw (fit (child-width item) w)] [ch (fit (child-height item) h)])
                 (bounds (+ (x b) (* col (+ w dx)) (/ (- w cw) 2))
                         (+ (y b) (* (div i columns) (+ h dy)) (/ (- h ch) 2))
                         cw ch)))
             children (iota (length children))))))

  ;; New elements start at their destination. Removed keys no longer hit.
  (define (interpolate from to t)
    (define (mix a b) (+ a (* (- b a) t)))
    (unless (and (number-in-range? t) (<= 0 t 1))
      (error 'interpolate "expected progress in [0,1]" t))
    (let ([index (and (layout-index to) (make-hashtable equal-hash equal?))])
      (make-layout
        (map (lambda (entry)
               (let* ([key (car entry)] [b (cdr entry)] [a (bounds-of from key)]
                      [box (if a
                               (bounds (mix (x a) (x b)) (mix (y a) (y b))
                                       (mix (width a) (width b)) (mix (height a) (height b)))
                               b)])
                 (when index (hashtable-set! index key box))
                 (if a (cons key box) entry)))
             (layout-entries to))
        index)))

  (bind-layout!
    (lambda (item)
      (define (axis share) (list (share-weight share) (share-low share) (share-high share)))
      (list (axis (child-width item)) (axis (child-height item))))))
