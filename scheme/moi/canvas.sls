(library (moi canvas)
  (export responsive! window-size! viewport safe-area insets display-scale backend accelerated? texture-limit
          with translate rotate scale opacity clip composite region
          backdrop backdrop-layer backdrop-blur glass shadow
          rectangle rounded-rect linear-gradient radial-gradient sweep-gradient fill-path
          asset-bytes make-bitmap bitmap? bitmap-rgba image image-size image-region fitted-image masked-image shader-image image-effect svg animation-info animated-image camera-preview
          label measure-text fit-text)
  (import (chezscheme) (prefix (moi private insets) edge:) (moi private paint-state) (only (moi private instrument) project-clip mark-region note-paint) (prefix (moi layout) l:)
          (only (moi text) grapheme-breaks))

  (define enable (foreign-procedure "moi_responsive" () int))
  (define resize-window (foreign-procedure "moi_window_size" (int int) int))
  (define (window-size! width height)
    (unless (for-all (lambda (n) (and (fixnum? n) (<= 1 n 16384))) (list width height))
      (error 'window-size! "expected positive logical dimensions up to 16384"))
    (not (zero? (resize-window width height))))
  (define metrics (foreign-procedure "moi_viewport" (u8*) void))
  (define backend (foreign-procedure "moi_backend" () string))
  (define texture-limit (foreign-procedure "moi_texture_limit" () int))
  (define (accelerated?) (not (string=? (backend) "software")))
  (define (responsive!)
    (when (zero? (enable)) (error 'responsive! "cannot enable responsive canvas")))
  (define (snapshot)
    (let ([data (make-bytevector 28)])
      (metrics data)
      (lambda (n) (bytevector-ieee-single-native-ref data (* n 4)))))
  (define (viewport)
    (let ([m (snapshot)]) (l:bounds 0 0 (m 0) (m 1))))
  (define (safe-area)
    (let ([m (snapshot)]) (l:bounds (m 3) (m 4) (m 5) (m 6))))
  (define-record-type edges (fields left top right bottom supported?))
  (define read-insets (foreign-procedure "moi_insets" (int u8*) int))
  (define (insets category)
    (define kind
      (case category
        [(system-bars) 0] [(cutout) 1] [(gestures) 2] [(keyboard) 3]
        [else (error 'insets "expected system-bars, cutout, gestures or keyboard" category)]))
    (define data (make-bytevector 16))
    (define (value i) (bytevector-ieee-single-native-ref data (* i 4)))
    (edge:observe!)
    (let ([supported? (positive? (read-insets kind data))])
      (make-edges (value 0) (value 1) (value 2) (value 3) supported?)))
  (define (display-scale) ((snapshot) 2))

  (define render-error (foreign-procedure "moi_render_error" () string))
  (define draw-round (foreign-procedure "moi_round" (u8* u8* int int int u8*) int))
  (define draw-path (foreign-procedure "moi_path" (u8* u8* int int int int u8*) int))

  (define (check who ok)
    (when (zero? ok) (error who (render-error))))
  (define (coordinate x)
    (unless (and (real? x) (<= -1000000 x 1000000))
      (error 'canvas "expected finite canvas coordinate" x))
    (inexact x))
  (define (pack xs)
    (let ([data (make-bytevector (* 8 (length xs)))])
      (do ([xs xs (cdr xs)] [i 0 (+ i 8)]) ((null? xs) data)
        (bytevector-ieee-double-native-set! data i (coordinate (car xs))))))
  ;; The standalone compiler erases the entire marker, including its inputs.
  (define-syntax region
    (lambda (form)
      (syntax-case form ()
        [(_ key bounds body more ...)
         (mark-region form #'(key bounds (matrix) (scissor) (alpha)) #'(let () body more ...))])))
  (define (composite mode thunk)
    (let ([v (case mode [(over) 0] [(add) 1] [(multiply) 2] [(copy) 3]
               [else (error 'composite "expected over, add, multiply or copy" mode)])])
      (parameterize ([blend v]) (thunk))))
  (define (pack-state)
    (note-paint (alpha))
    (pack (append (matrix) (cons (alpha) (scissor)) (list (blend)))))
  (define (transform a b c d x y thunk)
    (apply (lambda (aa bb cc dd xx yy)
             (parameterize ([matrix (list (+ (* aa a) (* cc b)) (+ (* bb a) (* dd b))
                                          (+ (* aa c) (* cc d)) (+ (* bb c) (* dd d))
                                          (+ xx (* aa x) (* cc y)) (+ yy (* bb x) (* dd y)))])
               (thunk)))
           (matrix)))
  (define (translate x y thunk) (transform 1 0 0 1 x y thunk))
  (define (scale x y thunk) (transform x 0 0 y 0 0 thunk))
  (define (rotate angle thunk)
    (let ([s (sin angle)] [c (cos angle)]) (transform c s (- s) c 0 0 thunk)))
  (define (opacity value thunk)
    (unless (<= 0 value 1) (error 'opacity "expected a value from 0 to 1" value))
    (parameterize ([alpha (* value (alpha))]) (thunk)))
  (define (clip bounds thunk)
    (define box (project-clip bounds))
    (apply (lambda (left top right bottom)
             (define (limit x bound) (max 0 (if (< bound 0) x (min x bound))))
             (parameterize ([scissor
                             (list (max left (l:x box)) (max top (l:y box))
                                   (limit (+ (l:x box) (l:width box)) right)
                                   (limit (+ (l:y box) (l:height box)) bottom))])
               (thunk)))
           (scissor)))

  ;; The names inside a scope are keywords, even under a prefixed import.
  ;; Resolve them here so a local variable called scale cannot capture one.
  (define-syntax with
    (lambda (form)
      (syntax-case form ()
        [(_ () body more ...) #'(let () body more ...)]
        [(_ ([op arg ...] rest ...) body more ...)
         (identifier? #'op)
         (let ([name (syntax->datum #'op)] [n (length (syntax->list #'(arg ...)))])
           (define (scope proc arity)
             (unless (= n arity)
               (syntax-violation 'with "wrong number of canvas arguments" form #'op))
             (with-syntax ([proc proc])
               #'(proc arg ... (lambda () (with (rest ...) body more ...)))))
           (case name
             [(translate) (scope #'translate 2)]
             [(rotate) (scope #'rotate 1)]
             [(scale) (scope #'scale 2)]
             [(opacity) (scope #'opacity 1)]
             [(clip) (scope #'clip 1)]
             [(composite) (scope #'composite 1)]
             [else (syntax-violation 'with "unknown canvas scope" form #'op)]))])))

  (define-record-type gradient (fields axis start end data))
  (define (rgb color)
    (unless (and (fixnum? color) (<= 0 color #xffffff))
      (error 'canvas "expected an RGB color" color))
    color)
  ;; The original two-color gradient stays on the vertex-only path.
  ;; For a ramp, pack its definition once and reuse it across frames.
  (define (ramp shape x y amount stops)
    (define (unit? x) (and (real? x) (<= 0 x 1)))
    (define (entry stop)
      (unless (and (list? stop) (<= 2 (length stop) 3)
                   (unit? (car stop)) (or (= (length stop) 2) (unit? (caddr stop))))
        (error 'gradient "expected (offset rgb [alpha]) in the unit interval" stop))
      (let ([c (rgb (cadr stop))])
        (list (car stop) (bitwise-bit-field c 16 24) (bitwise-bit-field c 8 16)
              (bitwise-bit-field c 0 8) (* 255 (if (= (length stop) 2) 1 (caddr stop))))))
    (unless (and (list? stops) (<= 2 (length stops) 16))
      (error 'gradient "expected two to sixteen stops"))
    (let ([values (map entry stops)])
      (unless (apply < (map (lambda (item) (inexact (car item))) values))
        (error 'gradient "stop offsets must increase"))
      (make-gradient (length stops) 0 0
        (pack (append (list shape x y amount) (apply append values))))))
  (define linear-gradient
    (case-lambda
      [(direction start end)
       (make-gradient (case direction
                        [(vertical) 0] [(horizontal) 1]
                        [else (error 'linear-gradient "expected vertical or horizontal" direction)])
                      (rgb start) (rgb end) #vu8())]
      [(angle stops)
       (ramp 0 0 0 (case angle [(horizontal) 0] [(vertical) (acos 0)] [else angle]) stops)]))
  (define (radial-gradient x y radius stops)
    (unless (and (real? radius) (> (inexact radius) 0))
      (error 'radial-gradient "expected a positive radius"))
    (ramp 1 x y radius stops))
  (define (sweep-gradient x y start stops) (ramp 2 x y start stops))
  (define (paint-with paint draw)
    (if (gradient? paint)
        (draw (gradient-start paint) (gradient-end paint) (gradient-axis paint) (gradient-data paint))
        (draw (rgb paint) paint 0 #vu8())))
  (define (rectangle box paint) (rounded-rect box 0 paint))
  (define (rounded-rect box radius paint)
    (when (< radius 0) (error 'rounded-rect "negative radius" radius))
    (let ([data (pack (list (l:x box) (l:y box) (l:width box) (l:height box) radius))])
      (paint-with paint
        (lambda (a b axis stops) (check 'rounded-rect (draw-round (pack-state) data a b axis stops))))))
  (define (fill-path points paint)
    (unless (and (list? points) (<= 3 (length points) 512)
                 (for-all (lambda (p) (and (list? p) (= 2 (length p)))) points))
      (error 'fill-path "expected 3 to 512 coordinate pairs"))
    (let ([data (pack (apply append points))])
      (paint-with paint
        (lambda (a b axis stops)
          (check 'fill-path (draw-path (pack-state) data (length points) a b axis stops))))))

  (define load-file (foreign-procedure "moi_asset" (string u8* int) int))
  (define png-size (foreign-procedure "moi_image_size" (string u8*) int))
  (define draw-image (foreign-procedure "moi_image" (u8* string u8*) int))
  (define (asset-name path)
    (unless (and (string? path) (positive? (string-length path))
                 (let loop ([i 0] [first? #t])
                   (if (= i (string-length path)) (not first?)
                       (let ([ch (string-ref path i)])
                         (and (not (memv ch '(#\\ #\: #\nul)))
                              (not (and first? (memv ch '(#\. #\/))))
                              (loop (+ i 1) (char=? ch #\/)))))))
      (error 'canvas "expected relative asset name with / separators" path))
    path)
  (define (asset-bytes path)
    (let ([n (load-file (asset-name path) #vu8() -1)])
      (when (< n 0) (error 'asset-bytes (render-error) path))
      (let ([data (make-bytevector n)])
        (unless (or (zero? n) (= n (load-file path data n)))
          (error 'asset-bytes (render-error) path))
        data)))
  (define (measure who get-size)
    (let ([data (make-bytevector 16)])
      (check who (get-size data))
      (l:bounds 0 0 (bytevector-ieee-double-native-ref data 0)
                    (bytevector-ieee-double-native-ref data 8))))
  (define-record-type (bitmap new-bitmap bitmap?)
    (fields key width height pixels))
  (define (make-bitmap width height rgba)
    (unless (and (fixnum? width) (positive? width) (fixnum? height) (positive? height)
                 (<= (* width height) 2097152) (bytevector? rgba)
                 (= (* 4 width height) (bytevector-length rgba)))
      (error 'make-bitmap "expected up to two megapixels of packed RGBA8"))
    (new-bitmap (string-append ":bitmap:" (gensym->unique-string (gensym)))
                width height (bytevector-copy rgba)))
  (define (bitmap-rgba bitmap)
    (bytevector-copy (bitmap-pixels bitmap)))
  (define upload (foreign-procedure "moi_bitmap" (string u8* int int string int) int))
  (define (image-key path mask luma)
    (if (bitmap? path)
        (let ([key (if mask (format "~a:~a:~a" (bitmap-key path) luma mask) (bitmap-key path))])
          (check 'image (upload key (bitmap-pixels path) (bitmap-width path) (bitmap-height path)
                                (or mask "") luma))
          key)
        (asset-name path)))
  (define (image-size path)
    (if (bitmap? path) (l:bounds 0 0 (bitmap-width path) (bitmap-height path))
        (measure 'image-size (lambda (out) (png-size (asset-name path) out)))))
  (define (image path box)
    (check 'image (draw-image (pack-state) (image-key path #f 0)
                              (pack (list (l:x box) (l:y box) (l:width box) (l:height box))))))
  (define start-layer (foreign-procedure "moi_backdrop_begin" (int) int))
  (define end-layer (foreign-procedure "moi_backdrop_end" () int))
  (define reuse-layer (foreign-procedure "moi_backdrop_reuse" () int))
  (define panel (foreign-procedure "moi_panel" (u8* u8* int) int))
  (define capturing? (make-parameter #f))
  (define last-layer #f)
  (define last-overlay #f)
  (define start-overlay (foreign-procedure "moi_overlay_begin" (int int) int))
  (define end-overlay (foreign-procedure "moi_overlay_end" (int) int))
  (define backdrop-layer
    (case-lambda
      [(key draw) (backdrop-layer key 'draw draw)]
      [(key mode draw)
       (unless (memq mode '(draw prepare)) (error 'backdrop-layer "expected draw or prepare" mode))
       (paint-overlay key (if (eq? mode 'draw) 1 0) draw)]))
  (define (paint-overlay key show draw)
    (when (capturing?) (error 'backdrop-layer "cannot nest captures"))
    (unless (procedure? draw) (error 'backdrop-layer "expected a drawing procedure"))
    (let ([stamp (and key last-layer (zero? (blend)) (list key (pack-state)))] [mode 1])
      (parameterize ([capturing? #t])
        (dynamic-wind
          (lambda ()
            (when stamp
              (set! mode (start-overlay (if (equal? stamp last-overlay) 1 0) show))
              (check 'backdrop-layer mode)
              (set! last-overlay #f)))
          (lambda () (when (or (= mode 2) (and (= mode 1) (= show 1))) (draw)))
          (lambda () (when (= mode 2) (check 'backdrop-layer (end-overlay show))))))
      (if (= mode 1) 'fallback (begin (set! last-overlay stamp) 'gpu))))
  (define backdrop
    (case-lambda
      [(color thunk) (backdrop color #f thunk)]
      [(color key thunk)
       (when (capturing?) (error 'backdrop "cannot nest backdrop captures"))
       (unless (procedure? thunk) (error 'backdrop "expected a drawing procedure"))
       (let ([stamp (and key (list key (rgb color) (pack-state)))])
         (if (and stamp (equal? stamp last-layer) (positive? (reuse-layer)))
             'gpu
             (capture-layer color stamp thunk)))]))
  (define (capture-layer color stamp thunk)
    (let ([result 0])
      (parameterize ([capturing? #t])
        (dynamic-wind
          (lambda ()
            (set! last-layer #f)
            (set! last-overlay #f)
            (set! result (start-layer (rgb color)))
            (check 'backdrop result))
          thunk
          (lambda () (check 'backdrop (end-layer)))))
      (if (= result 2) (begin (set! last-layer stamp) 'gpu) 'fallback)))
  (define (draw-panel who b corner blur color)
    (unless (and (>= corner 0) (< 0 (abs blur) 1000001))
      (error who "expected a nonnegative corner radius and a positive blur"))
    (let ([v (panel (pack-state)
                    (pack (list (l:x b) (l:y b) (l:width b) (l:height b) corner blur))
                    (rgb color))])
      (check who v)
      (if (= v 2) 'gpu 'fallback)))
  (define (backdrop-blur b corner blur)
    (unless (> blur 0) (error 'backdrop-blur "expected a positive blur"))
    (draw-panel 'backdrop-blur b corner blur #xffffff))
  (define (glass b corner blur color amount)
    (unless (<= 0 amount 1) (error 'glass "expected opacity from 0 to 1"))
    (rgb color)
    (let ([result (backdrop-blur b corner blur)])
      (opacity (if (eq? result 'gpu) amount 1)
        (lambda () (rounded-rect b corner color)))
      result))
  (define (shadow b corner blur color)
    (unless (> blur 0) (error 'shadow "expected a positive blur"))
    (let ([result (draw-panel 'shadow b corner (- blur) color)])
      (when (eq? result 'fallback)
        (for-each
          (lambda (k weight)
            (let* ([pad (* blur k)]
                   [box (l:bounds (- (l:x b) pad) (- (l:y b) pad)
                                  (+ (l:width b) (* pad 2)) (+ (l:height b) (* pad 2)))])
              (opacity weight (lambda () (rounded-rect box (+ corner pad) color)))))
          '(.8 .55 .3 0) '(.06 .12 .18 .27)))
      result))
  (define draw-shader
    (foreign-procedure "moi_shader_image" (u8* string u8* string u8*) int))
  (define (shader-image path box shader uniforms)
    (unless (and (list? uniforms) (= 4 (length uniforms)))
      (error 'shader-image "expected four uniform values"))
    (let ([result (draw-shader (pack-state) (asset-name path) (pack-box box)
                               (asset-name shader) (pack uniforms))])
      (check 'shader-image result)
      (if (= result 2) 'gpu 'fallback)))
  (define render-svg (foreign-procedure "moi_svg" (u8* string u8* int) int))
  (define render-gif (foreign-procedure "moi_gif" (u8* string u8* double int u8*) int))
  (define (pack-box box) (pack (list (l:x box) (l:y box) (l:width box) (l:height box))))
  (define draw-region (foreign-procedure "moi_region" (u8* string u8* u8* int) int))
  (define draw-masked (foreign-procedure "moi_masked" (u8* string string u8* int) int))
  (define image-region
    (case-lambda
      [(path source box) (image-region path source box #xffffff)]
      [(path source box tint)
       (check 'image-region
         (draw-region (pack-state) (image-key path #f 0) (pack-box source) (pack-box box) (rgb tint)))]))
  (define (fitted-image path box fit)
    (unless (memq fit '(cover contain)) (error 'fitted-image "expected cover or contain" fit))
    (let* ([orig (image-size path)] [w (l:width orig)] [h (l:height orig)]
           [dw (l:width box)] [dh (l:height box)]
           [ratio ((if (eq? fit 'cover) max min) (/ dw w) (/ dh h))])
      (when (and (positive? dw) (positive? dh))
        (let ([sw (min w (/ dw ratio))] [sh (min h (/ dh ratio))])
          (image-region path (l:bounds (/ (- w sw) 2) (/ (- h sh) 2) sw sh)
            (l:bounds (+ (l:x box) (/ (- dw (* sw ratio)) 2))
                      (+ (l:y box) (/ (- dh (* sh ratio)) 2)) (* sw ratio) (* sh ratio)))))))
  (define masked-image
    (case-lambda
      [(path mask box) (masked-image path mask box 'alpha)]
      [(path mask box channel)
       (let ([mode (case channel [(alpha) 0] [(luminance) 1]
                     [else (error 'masked-image "expected alpha or luminance" channel)])])
         (check 'masked-image
           (if (bitmap? path)
               (draw-image (pack-state) (image-key path (asset-name mask) mode) (pack-box box))
               (draw-masked (pack-state) (asset-name path) (asset-name mask) (pack-box box) mode))))]))
  (define svg
    (case-lambda
      [(path box) (svg path box #xffffff)]
      [(path box tint)
       (check 'svg (render-svg (pack-state) (asset-name path) (pack-box box) (rgb tint)))]))
  (define (animation-info path)
    (let ([info (make-bytevector 32)])
      (define (get i) (bytevector-ieee-double-native-ref info i))
      (check 'animation-info (render-gif #vu8() (asset-name path) #vu8() 0.0 -1 info))
      (values (l:bounds 0 0 (get 0) (get 8)) (exact (get 16)) (get 24))))
  (define animated-image
    (case-lambda
      [(path box seconds) (animated-image path box seconds #t)]
      [(path box seconds loop?)
       (unless (and (boolean? loop?) (real? seconds) (>= seconds 0)
                    (finite? (* 1000.0 seconds)))
         (error 'animated-image "expected nonnegative elapsed seconds and a loop flag"))
       (let ([n (render-gif (pack-state) (asset-name path) (pack-box box)
                            (inexact seconds) (if loop? 1 0) #vu8())])
         (check 'animated-image n)
         (- n 1))]))
  (define draw-camera
    (and (foreign-entry? "moi_camera_preview")
         (foreign-procedure "moi_camera_preview" (u8* u8*) int)))
  (define (camera-preview box)
    (and draw-camera
         (positive? (draw-camera (pack-state)
                       (pack (list (l:x box) (l:y box) (l:width box) (l:height box)))))))
  (define filter-image (foreign-procedure "moi_image_effect" (u8* string u8* int) int))
  (define (image-effect path box effect)
    (let ([result (filter-image (pack-state) (asset-name path)
                    (pack (list (l:x box) (l:y box) (l:width box) (l:height box)))
                    (case effect
                      [(grayscale) 0] [(invert) 1]
                      [else (error 'image-effect "expected grayscale or invert" effect)]))])
      (check 'image-effect result)
      (if (= result 2) 'gpu 'cpu)))

  (define text-size (foreign-procedure "moi_measure" (string string double int u8*) int))
  (define draw-label
    (foreign-procedure "moi_label" (u8* string string double double double int int) int))
  (define (font-weight weight)
    (case weight
      [(normal) 400] [(medium) 500] [(semibold) 600] [(bold) 700]
      [else (error 'canvas "expected normal, medium, semibold or bold" weight)]))
  (define (font-name font) (if font (asset-name font) ""))
  (define (label-size size text)
    (unless (and (real? size) (< 0 size 1025)
                 (string? text) (<= (string-length text) 8192)
                 (not (memv #\nul (string->list text))))
      (error 'canvas "invalid label size or text" size))
    (inexact size))
  (define measure-text
    (case-lambda
      [(size text) (measure-text size text #f)]
      [(size text font) (measure-text size text font 'normal)]
      [(size text font weight)
       (measure 'measure-text
         (lambda (out) (text-size text (font-name font) (label-size size text) (font-weight weight) out)))]))
  (define fit-text
    (case-lambda
      [(text size font width) (fit-text text size font width 'normal)]
      [(text size font width weight)
       (define (fits? s) (<= (l:width (measure-text size s font weight)) width))
       (cond
         [(or (<= width 0) (string=? text "")) ""]
         [(and (<= (string-length text) 8192) (fits? text)) text]
         [(not (fits? "…")) ""]
         [else
          ;; Treat the last boundary as exclusive. Even at the label limit
          ;; reserve one scalar for the ellipsis and never split a cluster.
          (let ([ends (list->vector
                        (grapheme-breaks (if (> (string-length text) 8192)
                                             (substring text 0 8192) text)))])
            (let search ([lo 0] [hi (- (vector-length ends) 1)] [best "…"])
              (if (<= (- hi lo) 1) best
                  (let* ([mid (div (+ lo hi) 2)]
                         [s (string-append (substring text 0 (vector-ref ends mid)) "…")])
                    (if (fits? s) (search mid hi s) (search lo mid best))))))])]))
  (define label
    (case-lambda
      [(x y size color text) (label x y size color text #f)]
      [(x y size color text font) (label x y size color text font 'normal)]
      [(x y size color text font weight)
       (check 'label (draw-label (pack-state) text (font-name font) (label-size size text)
                                 (coordinate x) (coordinate y) (rgb color) (font-weight weight)))])))
