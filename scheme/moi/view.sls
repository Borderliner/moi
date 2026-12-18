(library (moi view)
  (export run run-sized run-viewport system-bars! autofocus on-submit on-back on-wheel
          scroll-view lazy-column estimated-height content-padding scroll-indicators scroll-to scroll-by scroll-position scroll-limit
          scroll-to! scroll-by! node-visible-bounds
          with for define-component memo
          switch radio slider slider-preview progress-bar choice node-range slider-track accessible-name node-accessible-name
          row column stack inset size label button text-button node-text-button? checkbox field canvas spacer
          field-content field-text-bounds focus-within?
          text-area input-mode validation-error direction selection selected-text
          node-input-mode node-error node-multiline? node-direction
          disabled inert selected paint gestures focus-visible? default-paint clip-children
          at paint-local interaction root-animation presence slide-in slide-out
          transition enter-from slide shared offset animate animated animation-time marquee advance! animating? reduced-motion? set-reduced-motion!
          reduce-motion? transparency?
          themed type-style surface node-theme node-type node-finish
          keyed typography corner-radius checkmark icon-button
          node-font-size node-font-weight node-text-color node-radius node-icon
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor input!
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter native-view native-dock native-views?)
  (import (chezscheme) (prefix (moi private insets) edge:) (moi view tree) (only (moi private preferences) glass-allowed?) (only (moi private instrument) with-paint-node) (only (moi private loop) run-ui)
          (prefix (moi private session) session:) (prefix (moi private trace) trace:)
          (prefix (moi private reactive) r:)
          (prefix (moi private embedded) embedded:)
          (only (moi private editor) reject-pending!)
          (prefix (moi private field) f:) (prefix (moi clipboard) clip:)
          (only (moi private native) clear pointer-x pointer-y)
          (prefix (moi layout) l:) (prefix (moi canvas) c:) (prefix (moi theme) t:))

  (define-syntax paint-local
    (syntax-rules ()
      [(_ (tree node width height) element body0 body ...)
       (paint
         (lambda (tree node)
           (let ([box (node-bounds node)])
             (c:translate (l:x box) (l:y box)
               (lambda ()
                 (let ([width (l:width box)] [height (l:height box)])
                   body0 body ...)))))
         element)]))

  (define inset-revision (foreign-procedure "moi_inset_revision" () unsigned-32))
  (define frame-interval (foreign-procedure "moi_ui_interval" () double))
  (define bars (foreign-procedure "moi_ui_bars" (int) void))
  (define (system-bars! dark-status? dark-navigation?)
    (unless (and (boolean? dark-status?) (boolean? dark-navigation?))
      (error 'system-bars! "expected two boolean icon settings"))
    (bars (+ (if dark-status? 1 0) (if dark-navigation? 2 0))))
  (define system-reduced (foreign-procedure "moi_ui_reduced" () int))
  (define reduce-motion? (make-parameter #f
    (lambda (flag)
      (unless (boolean? flag) (error 'reduce-motion? "expected a boolean" flag))
      flag)))
  (define transparency? (make-parameter #t
    (lambda (flag)
      (unless (boolean? flag) (error 'transparency? "expected a boolean" flag))
      flag)))
  (define handle-back! (foreign-procedure "moi_ui_back" (int) void))
  (define enable! (foreign-procedure "moi_ui_enable" () void))
  (define kind (foreign-procedure "moi_ui_kind" () string))
  (define input-text (foreign-procedure "moi_ui_text" () string))
  (define px (foreign-procedure "moi_ui_x" () double))
  (define py (foreign-procedure "moi_ui_y" () double))
  (define wheel-x (foreign-procedure "moi_ui_wheel_x" () double))
  (define wheel-y (foreign-procedure "moi_ui_wheel_y" () double))
  (define input-seconds (foreign-procedure "moi_ui_input_seconds" () double))
  (define latest-drag! (foreign-procedure "moi_ui_latest_drag" () void))
  (define keyboard (foreign-procedure "moi_ui_keyboard" (double double double double double int) void))
  (define shifted (foreign-procedure "moi_ui_shift" () int))
  (define target-id (foreign-procedure "moi_ui_target" () int))
  (define progress-value (foreign-procedure "moi_ui_progress" () double))
  (define (number-label value)
    (if (integer? value) (number->string (exact value)) (number->string (inexact value))))
  (define item! (foreign-procedure "moi_ui_item"
                  (int int int string string double double double double double double double) void))
  (define publish! (foreign-procedure "moi_ui_publish" () void))
  (define (snapshot tree focus)
    (map (lambda (n)
           (let* ([b (node-visible-bounds n)] [value (node-value n)]
                  [range (node-range n)]
                  [role (case (node-role n)
                          [(label) 0] [(button) 1] [(checkbox) 2] [(field) 3]
                          [(switch) 5] [(radio) 6] [(slider) 7] [(progress) 8]
                          [(choice) 9] [else 4])])
             (list (node-id n) role
                   (+ (if (node-enabled? n) 1 0) (if (eq? n focus) 2 0)
                      (if (node-selected? n) 4 0) (if (eq? value #t) 8 0)
                      (if (and (= role 4) (> (scroll-position n) 0)) 16 0)
                      (if (and (= role 4) (< (scroll-position n) (scroll-limit n))) 32 0)
                      (if (and (= role 7) (> value (car range))) 16 0)
                      (if (and (= role 7) (< value (cadr range))) 32 0)
                      (if (eq? (node-input-mode n) 'password) 64 0)
                      (if (node-multiline? n) 128 0) (if (node-error n) 256 0))
                   (cond [(= role 4) "Scroll"]
                         [(node-error n) (string-append (node-accessible-name n) ". " (node-error n))]
                         [else (node-accessible-name n)])
                   (cond [(string? value) value] [range (number-label value)] [else ""])
                   (inexact (l:x b)) (inexact (l:y b))
                   (inexact (l:width b)) (inexact (l:height b))
                   (if range (inexact (car range)) 0.0) (if range (inexact (cadr range)) 0.0)
                   (if range (inexact value) 0.0))))
         (semantics tree)))
  (define (read-event tracking?)
    (let ([tag (string->symbol (kind))])
      (case tag
        [(up-arrow down-arrow left right home end)
         (let ([key (case tag [(up-arrow) 'up] [(down-arrow) 'down] [else tag])])
           (if (positive? (shifted)) (list 'key key 'shift) (list 'key key)))]
        [(down touch-down move up)
         ;; Dispatch may trail the finger by several presented frames.
         (when (and tracking? (eq? tag 'move)) (latest-drag!))
         (list tag (px) (py) (input-seconds))]
        [(set-progress) (list tag (target-id) (progress-value))]
        [(focus activate page-backward page-forward) (list tag (target-id))]
        [(hover) (list tag (px) (py))]
        [(wheel) (list tag (wheel-y) (wheel-x) (px) (py))]
        [(text compose) (list tag (input-text))]
        [(cancel blur) (list tag)]
        [else (list 'key tag)])))

  (define (text-size n) (node-font-size n))
  (define (measure n text) (c:measure-text (text-size n) text (t:font (node-theme n)) (node-font-weight n)))
  (define (line n box left color text)
    (let ([metrics (measure n text)])
      (c:label (or left (+ (l:x box) (/ (- (l:width box) (l:width metrics)) 2)))
               (+ (l:y box) (/ (- (l:height box) (l:height metrics)) 2))
               (text-size n) color text (t:font (node-theme n)) (node-font-weight n))))

  (define (sync-keyboard tree)
    (let ([n (focused tree)])
      (if (and n (eq? 'field (node-role n)))
          (let-values ([(b caret) (f:keyboard-area tree n)])
            (keyboard (inexact (l:x b)) (inexact (l:y b))
                      (inexact (l:width b)) (inexact (l:height b)) (inexact caret)
                      (case (node-input-mode n)
                        [(password) 1] [(number) 2] [(email) 3]
                        [else (if (node-multiline? n) 4 0)])))
          (keyboard 0.0 0.0 0.0 0.0 0.0 0))))

  (define (glass-alpha n)
    (if (eq? (node-finish n) 'glass)
        (t:glass-opacity (node-theme n) (c:accelerated?) (and (transparency?) (glass-allowed?))) 1))

  (define (paint-surface n)
    (let* ([theme (node-theme n)] [b (node-bounds n)] [r (node-radius n)]
           [alpha (glass-alpha n)])
      (when (< alpha 1)
        (c:backdrop-blur b r 7)
        (c:opacity .4 (lambda () (c:rounded-rect b r (t:color theme 'outline)))))
      (c:opacity alpha (lambda ()
        (let ([edge (if (< alpha 1) 1 0)])
          (c:rounded-rect (l:inset b edge) (max 0 (- r edge)) (t:color theme 'surface)))))))

  (define (paint-check n b)
    (define theme (node-theme n))
    (define side (max 18 (+ 3 (text-size n))))
    (define x (+ (l:x b) (if (node-icon n) (/ (- (l:width b) side) 2) (t:space theme 'lg))))
    (define y (+ (l:y b) (/ (- (l:height b) side) 2)))
    (define mark (l:bounds x y side side))
    (define r (t:radius theme 'mark))
    (c:rounded-rect mark r (t:color theme (if (node-value n) 'accent 'outline)))
    (if (node-value n)
        ;; Use a vector tick so a custom font may omit the checkmark glyph.
        (c:translate x y (lambda ()
          (c:scale side side (lambda ()
            (c:fill-path '((.17 .50) (.27 .40) (.43 .56) (.73 .24) (.83 .34) (.43 .77))
                         (t:color theme 'on-accent))))))
        (c:rounded-rect (l:inset mark 2) (max 0 (- r 2)) (t:color theme 'control)))
    (unless (node-icon n)
      (line n b (+ x side (t:space theme 'sm)) (t:color theme 'text) (node-name n))))

  (define (paint-icon icon b tint)
    (let* ([side (min 24 (* .54 (min (l:width b) (l:height b))))]
           [x (+ (l:x b) (/ (- (l:width b) side) 2))]
           [y (+ (l:y b) (/ (- (l:height b) side) 2))])
      (if (string? icon)
          (c:svg icon (l:bounds x y side side) tint)
          (c:translate x y (lambda ()
            (c:scale side side (lambda ()
              (case icon
                [(star)
                 (c:fill-path '((.5 0) (.65 .32) (1 .38) (.75 .63) (.81 .98)
                                (.5 .81) (.19 .98) (.25 .63) (0 .38) (.35 .32)) tint)]
                [(plus)
                 (c:rectangle (l:bounds 0 .44 1 .12) tint)
                 (c:rectangle (l:bounds .44 0 .12 1) tint)]
                [(close)
                 (c:fill-path '((.09 .18) (.18 .09) (.91 .82) (.82 .91)) tint)
                 (c:fill-path '((.09 .82) (.82 .09) (.91 .18) (.18 .91)) tint)]))))))))

  (define (paint-toggle n b)
    (define theme (node-theme n))
    (define (color k) (t:color theme k))
    (define rtl? (eq? (node-direction n) 'rtl))
    (let* ([switch? (eq? (node-role n) 'switch)]
           [w (if switch? 42 21)] [h (if switch? 24 21)]
           [x (+ (l:x b) (if rtl? (- (l:width b) 16 w) 16))]
           [y (+ (l:y b) (/ (- (l:height b) h) 2))]
           [box (l:bounds x y w h)] [on? (node-value n)])
      (c:rounded-rect box (/ h 2) (color (if on? 'accent 'outline)))
      (if switch?
          (let* ([v (animated n 'toggle)] [p (if rtl? (- 1 v) v)])
            (c:rounded-rect (l:bounds (+ x 3 (* p (- w h))) (+ y 3) 18 18)
                            9 (color (if on? 'on-accent 'surface))))
          (begin
            (c:rounded-rect (l:inset box 2) (/ h 2) (color 'control))
            (when on? (c:rounded-rect (l:inset box 5) (/ h 2) (color 'accent)))))
      (let ([label (l:bounds (+ (l:x b) (if rtl? 16 (+ w 26))) (l:y b)
                             (max 0 (- (l:width b) w 42)) (l:height b))])
        (c:clip label (lambda () (line n label (l:x label) (color 'text) (node-name n)))))))

  (define (paint-range n b)
    (define (color k) (t:color (node-theme n) k))
    (let* ([range (node-range n)] [value (node-value n)]
           [progress? (eq? (node-role n) 'progress)]
           [text (if progress? (format "~a%" (exact (round (* value 100)))) (number-label value))]
           [track (slider-track n)] [x (l:x track)] [width (l:width track)] [y (l:y track)]
           [p (/ (- value (car range)) (- (cadr range) (car range)))]
           [rtl? (eq? (node-direction n) 'rtl)] [fill (* width p)]
           [point (+ x (if rtl? (- width fill) fill))]
           [top (l:bounds x (l:y b) width (* (l:height b) .5))]
           [right (- (+ x width) (l:width (measure n text)))])
      (c:clip (l:bounds x (l:y b) (max 0 (- right x 6)) (l:height top))
        (lambda () (line n top x (color 'text) (node-name n))))
      (line n top right (color 'muted) text)
      (c:rounded-rect track 2 (color 'outline))
      (when (> fill 0) (c:rounded-rect (l:bounds (if rtl? point x) y fill 4) 2 (color 'accent)))
      (unless progress?
        (c:rounded-rect (l:bounds (- point 9) (- y 7) 18 18) 9 (color 'accent))
        (c:rounded-rect (l:bounds (- point 4) (- y 2) 8 8) 4 (color 'on-accent)))))

  (define (paint-choice n b)
    (define (color k) (t:color (node-theme n) k))
    (let* ([right (+ (l:x b) (l:width b))] [x (- right 25)]
           [y (+ (l:y b) (/ (l:height b) 2))])
      (c:clip (l:bounds (l:x b) (l:y b) (max 0 (- (l:width b) 44)) (l:height b))
        (lambda () (line n b (+ (l:x b) 16) (color 'text)
                         (string-append (node-name n) "   " (node-value n)))))
      (c:translate x y (lambda ()
        (c:rotate (if (node-selected? n) 3.141592653589793 0)
          (lambda () (c:fill-path '((-6 -3) (6 -3) (0 4)) (color 'accent))))))))

  (define (default-paint tree n)
    (define theme (node-theme n))
    (define (color key) (t:color theme key))
    (let* ([b (node-bounds n)] [name (node-name n)] [role (node-role n)]
           [focus? (if (eq? role 'field) (focus-within? tree n)
                       (and (focus-visible? tree) (eq? (focused tree) n)))]
           [active? (eq? (pressed tree) n)]
           [over? (eq? (hovered tree) n)]
           [primary? (and (eq? role 'button) (node-selected? n))])
      (case role
        [(surface) (paint-surface n)]
        [(skeleton) (c:rounded-rect b (t:radius theme 'mark) (color 'control))]
        [(backdrop)
         (if (node-value n)
             (c:opacity (* .42 (backdrop-level n)) (lambda () (c:rectangle b #x080d18)))
             (c:rectangle b (color 'background)))]
        [(label) (line n b #f (node-text-color n) name)]
        [(progress) (paint-range n b)]
        [(button checkbox field switch radio slider choice)
         (let* ([ring (t:space theme 'ring)] [r (node-radius n)]
                [face (l:inset b ring)] [plain? (or (node-text-button? n) (node-icon n))]
                [border (if (or plain? primary?) 0 1)]
                [fill (if primary?
                          (cond [active? 'accent-pressed] [over? 'accent-hover] [else 'accent])
                          (cond [active? 'pressed] [over? 'hover] [else 'control]))])
           (when focus? (c:rounded-rect b (+ r ring) (color 'focus)))
           (when (and (not plain?) (not primary?) (node-enabled? n))
             (c:rounded-rect face r (color (if (node-error n) 'danger 'outline))))
           (when (or (not plain?) primary? focus? active? over?)
             (c:rounded-rect (l:inset face border) (max 0 (- r border)) (color fill))))
         (case role
           [(button)
            (let ([tint (color (if primary? 'on-accent 'text))])
              (if (node-icon n) (paint-icon (node-icon n) b tint) (line n b #f tint name)))]
           [(checkbox) (paint-check n b)]
           [(switch radio) (paint-toggle n b)]
           [(slider) (paint-range n b)]
           [(choice) (paint-choice n b)]
           [(field) (f:paint-field tree n)])])))

  (define (draw-tooltip active)
    (let* ([n (car active)] [hint (cdr active)] [anchor (node-visible-bounds n)]
           [safe (l:inset (c:safe-area) 4)] [theme (node-theme n)]
           [size (t:type-size theme 'caption)] [font (t:font theme)]
           [text (c:measure-text size hint font)]
           [w (min (l:width safe) (+ 24 (l:width text)))]
           [h (min (l:height safe) (+ 16 (l:height text)))]
           [x (max (l:x safe) (min (+ (l:x anchor) (/ (- (l:width anchor) w) 2))
                                   (- (+ (l:x safe) (l:width safe)) w)))]
           [above (- (l:y anchor) 6 h)]
           [y (if (>= above (l:y safe)) above
                  (min (+ (l:y anchor) (l:height anchor) 6)
                       (- (+ (l:y safe) (l:height safe)) h)))]
           [box (l:bounds x y w h)])
      (c:rounded-rect box 8 (t:color theme 'text))
      (c:clip (l:inset box 8)
        (lambda () (c:label (+ x 12) (+ y 8) size (t:color theme 'surface) hint font)))))

  (define (draw tree screen)
    (define items (nodes tree))
    (define background (t:color (node-theme (car items)) 'background))
    (define indicators
      (make-indicator-painter tree
        (lambda (n box alpha)
          (c:opacity alpha
            (lambda ()
              (c:rounded-rect box (/ (min (l:width box) (l:height box)) 2)
                              (t:color (node-theme n) 'outline)))))))
    (define (paint n)
      (indicators n)
      (let ([box (node-visible-bounds n)])
        (when (and (positive? (l:width box)) (positive? (l:height box))
                   (< (l:x box) (l:width screen)) (< (l:y box) (l:height screen))
                   (> (+ (l:x box) (l:width box)) 0) (> (+ (l:y box) (l:height box)) 0)
                   (not (hidden-source? tree n))
                   (or (node-painter n) (memq (node-role n) '(label button field checkbox switch radio slider progress choice surface backdrop skeleton))))
          (c:clip box (lambda ()
            (c:opacity (if (or (node-enabled? n) (eq? (node-role n) 'surface)) 1 .5)
              (lambda () (with-paint-node n ((or (node-painter n) default-paint) tree n)))))))))
    ;; Capture only the scene behind the first glass panel. Every glass
    ;; surface samples that same scene so overlays cannot feed back.
    (define front
      (and (transparency?) (string=? (c:backend) "gpu")
           (memp (lambda (n)
                   (and (eq? (node-role n) 'surface) (not (node-painter n))
                        (< (glass-alpha n) 1) (not (hidden-source? tree n))
                        (let ([b (node-visible-bounds n)])
                          (and (positive? (l:width b)) (positive? (l:height b))))))
                 items)))
    (if front
        (begin
          (c:backdrop background
            (lambda ()
              (let loop ([xs items])
                (unless (eq? xs front) (paint (car xs)) (loop (cdr xs))))))
          (for-each paint front))
        (begin (clear background) (for-each paint items)))
    (indicators #f)
    (cond [(active-tooltip tree) => draw-tooltip]))

  (define (native-views?) (foreign-entry? "moi_view_scene"))
  (define (mount initial update view on-error mode)
    (define tree (make-tree))
    (define platform
      (and (native-views?)
           (embedded:make-host (foreign-procedure "moi_view_scene" (u8* int) int))))
    (define current #f)
    (define view-cell #f)
    (define revision -1)
    (define area #f)
    (define previous #f)
    (define published-nodes #f)
    (define published-revision -1)
    (define published-focus #f)
    (define last-frame #f)
    (define paint-frame (make-frame-painter))
    (define menu-owner #f)
    (define menu-press #f)
    (define touch-start #f)
    (define (field-id)
      (let ([n (focused tree)])
        (and n (eq? (node-role n) 'field) (node-id n))))
    (define (close-menu!)
      (set! menu-owner #f)
      (set! menu-press #f)
      (set! touch-start #f))
    (define (display-view model wall)
      (define now (session:motion-time wall))
      (set-reduced-motion! tree (or (reduce-motion?) (not (zero? (system-reduced)))))
      ;; Advance the previous targets first. A new transition must never
      ;; inherit the time spent idle before its initiating event.
      (when last-frame (advance! tree (- now last-frame)))
      (set! last-frame now)
      (edge:refresh! (inset-revision) (c:display-scale))
      (let* ([safe (c:safe-area)] [screen (c:viewport)]
             [dimensions (list (l:x safe) (l:y safe) (l:width safe) (l:height safe)
                               (l:width screen) (l:height screen))]
             [resized? (not (equal? area dimensions))]
             [reload? (session:refreshed?)]
             [changed? (or reload? (not view-cell) (not (eq? model current)))])
        (when reload? (forget-components! tree))
        (when (or changed? (and mode resized?))
          (set! view-cell
            (r:computed
              (trace:built 'view
                (lambda ()
                  (case mode
                    [(viewport) (view model screen safe)]
                    [(safe) (view model safe)]
                    [else (view model)])))
              'view))
          (set! current model))
        (cond [(or changed? resized? (not (= revision (r:epoch))))
          (let ([description (trace:measure 'view (r:peek view-cell))])
            (trace:measure 'layout
              (reconcile! tree description (if (eq? mode 'viewport) screen safe))))
          (set! revision (r:epoch))
          (session:observe! tree view-cell)
          (set! area dimensions)]
          ;; A reducer can veto an edit by returning the identical model.
          ;; Settle it before keyboard sync and paint even on a cached frame.
          [else (reject-pending! (tree-editor tree))])
        ;; A retiring modal changes Back ownership on its final frame even
        ;; when the app model has not changed.
        (unless (eq? published-nodes (nodes tree))
          (handle-back! (if (or (modal-closing? tree) (back-message tree)) 1 0)))
        (session:sync-capture! handle-back! close-menu!)
        (trace:measure 'semantics
          ;; Reconciliation replaces the node list. In between, only
          ;; scrolling, animated bounds, focus and scale affect semantics.
          (let ([scale (c:display-scale)] [focus (focused tree)])
            (unless (and (eq? published-nodes (nodes tree))
                         (= published-revision (tree-revision tree))
                         (eq? published-focus focus) (= scale (car previous)))
              (let ([next (cons scale (snapshot tree focus))])
                (when platform (embedded:sync! platform tree scale))
                (unless (equal? previous next)
                  (for-each (lambda (entry) (apply item! entry)) (cdr next))
                  (publish!)
                  (set! previous next)))
              (set! published-nodes (nodes tree))
              (set! published-revision (tree-revision tree))
              (set! published-focus focus)))
          (sync-keyboard tree))
        (let ([continuous?
                (trace:measure 'draw
                  (session:paint! paint-frame now (reduced-motion? tree) draw tree screen))])
          (when menu-owner
            (if (eqv? menu-owner (field-id))
                (f:paint-menu tree menu-press)
                (close-menu!)))
          (and (or continuous? (animating? tree)) (frame-interval)))))
    (define (interaction)
      (list menu-owner menu-press (tree-revision tree) (focused tree) (focus-visible? tree) (hovered tree) (pressed tree)
            (cursor tree) (selection tree) (composition tree)))
    (define (dispatch event)
      (let ([n (focused tree)])
        (if (and (eq? (car event) 'key) n (eq? (node-role n) 'field))
            (case (cadr event)
              [(copy cut)
               (let ([value (selected-text tree)])
                 (and value (clip:write-text! value) (eq? (cadr event) 'cut) (input! tree event)))]
              [(paste) (input! tree (list 'paste (clip:read-text)))]
              [else (input! tree event)])
            (input! tree event))))
    (define (pointer-action event)
      (define (hit-action)
        (and menu-owner (eqv? menu-owner (field-id))
             (f:action tree (cadr event) (caddr event))))
      (case (car event)
        [(down touch-down)
         (cond [(hit-action) => (lambda (item) (set! menu-press item) #f)]
               [else
                (close-menu!)
                (let ([result (dispatch event)])
                  (when (field-id) (set! touch-start (cadddr event)))
                  result)])]
        [(up)
         (cond
           [menu-press
            (let ([key (and (eq? (hit-action) menu-press) menu-press)] [owner menu-owner])
              (close-menu!)
              (when (eq? key 'select-all) (set! menu-owner owner))
              (and key (dispatch (list 'key key))))]
           [else
            (let* ([result (dispatch event)] [r (selection tree)])
              (when (and touch-start (field-id) (or (>= (- (cadddr event) touch-start) .5) (< (car r) (cdr r))))
                (set! menu-owner (field-id)))
              (set! touch-start #f)
              result)])]
        [(move hover) (and (not menu-press) (dispatch event))]
        [else (close-menu!) (dispatch event)]))
    (define (route code now)
      (cond
        [(= code 10)
         (values #f (and platform (embedded:receive platform ((foreign-procedure "moi_view_event" () utf-8)))))]
        [(and (= code 6) (session:capture?))
         (session:pick-event! (read-event #f)) (values #t #f)]
        [else (route-input code now)]))
    (define (route-input code now)
      (let* ([before (interaction)]
             [message
              (parameterize ([field-hit f:hit] [field-move f:move])
               (case code
                [(2) ; synthetic taps used by --smoke
                 (input! tree (list 'down (pointer-x) (pointer-y) now))
                 (input! tree (list 'up (pointer-x) (pointer-y) now))]
                [(3) (close-menu!) (input! tree '(cancel))]
                [else
                 (let ([event (read-event (tracking-position? tree))])
                   ;; Exclude idle time from the first animated wheel step.
                   (when (and (eq? (car event) 'wheel) (not (animating? tree)))
                     (set! last-frame (session:motion-time now)))
                   (pointer-action event))]))])
        (values (or (= code 2) message (not (equal? before (interaction)))) message)))
    (c:responsive!)
    (enable!)
    (run-ui initial update display-view on-error route))

  (define (start initial update view on-error mode)
    (session:attach mount initial update view on-error mode))
  (define run
    (case-lambda
      [(initial update view) (start initial update view #f #f)]
      [(initial update view on-error) (start initial update view on-error #f)]))
  (define run-sized
    (case-lambda
      [(initial update view) (start initial update view #f 'safe)]
      [(initial update view on-error) (start initial update view on-error 'safe)]))
  (define run-viewport
    (case-lambda
      [(initial update view) (start initial update view #f 'viewport)]
      [(initial update view on-error) (start initial update view on-error 'viewport)])))
