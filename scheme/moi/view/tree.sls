(library (moi view tree)
  (export (rename (with-modifiers with)) for define-component memo
          forget-components! component-cells make-indicator-painter
          text-area input-mode validation-error direction selection selected-text
          node-input-mode node-error node-multiline? node-direction
          field-hit field-move tree-editor hidden-source? backdrop modal-layer modal-closing? backdrop-level inherit-actions constrain-like
          switch radio slider slider-preview progress-bar choice matrix tooltip active-tooltip placeholder node-range slider-track accessible-name node-accessible-name
          row column stack inset size label button text-button node-text-button? checkbox field canvas spacer
          field-content field-text-bounds focus-within?
          scroll-view lazy-column estimated-height content-padding scroll-indicators scroll-to scroll-by scroll-position scroll-limit
          scroll-to! scroll-by! node-visible-bounds
          tree-revision tree-dragging tracking-position?
          themed type-style surface node-theme node-type node-finish
          keyed typography corner-radius checkmark icon-button
          node-font-size node-font-weight node-text-color node-radius node-icon
          disabled inert selected paint gestures focus-visible? at interaction root-animation clip-children
          presence slide-in slide-out
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter node-children native-view native-dock native-visible?
          transition enter-from slide shared offset animate animated animation-time marquee make-frame-painter advance! animating? reduced-motion? set-reduced-motion!
          autofocus on-submit on-back on-wheel back-message input!)
  (import (chezscheme) (moi private instrument) (prefix (moi private trace) trace:) (prefix (moi private reactive) r:) (prefix (moi private editor) e:) (prefix (moi text) txt:)
          (prefix (moi layout) l:) (prefix (moi motion) m:)
          (prefix (moi theme) t:) (prefix (moi private scroll) s:) (prefix (moi private heights) h:)
          (prefix (moi private motion-lab) lab:))

  ;; Elements are values. Modifiers return a new description so a shared
  ;; subtree can be used in several places without sharing interaction state.
  (define-record-type (element new-element element?)
    (fields key kind options children dynamic?))
  (define (make-element key kind options children)
    (new-element key kind options children
      (or (eq? kind 'memo) (exists element-dynamic? children))))

  ;; A deferred component occupies the same slot as the element it returns.
  ;; The cache belongs to one mounted tree and follows keyed sibling moves.
  (define (memo key inputs build)
    (unless (procedure? build) (error 'memo "expected a build procedure" key))
    (make-element key 'memo (list (cons 'component (cons inputs (keep-owner build)))) '()))
  (define-record-type branch (fields key inputs cell raw options result children))
  (define (component-cell key thunk)
    (r:computed (trace:built 'component thunk) (if (or (string? key) (symbol? key)) key #f)))
  (define (resolve el old)
    (let* ([key (element-key el)]
           [prior (and old (equal? key (branch-key old)) old)]
           [entry (and (eq? (element-kind el) 'memo) (option el 'component #f))]
           [inputs (and entry (car entry))]
           [cell (and entry
                      (or (and prior (equal? inputs (branch-inputs prior)) (branch-cell prior))
                          (component-cell key (cdr entry))))]
           [raw (if cell (r:peek cell) el)]
           [opts (and entry (remp (lambda (p) (eq? (car p) 'component)) (element-options el)))]
           [same (and prior (eq? raw (branch-raw prior)) (equal? opts (branch-options prior)))]
           [previous (and prior (branch-children prior))]
           [children (and (element? raw) (element-dynamic? raw) (make-hashtable equal-hash equal?))])
      (define (child part)
        (if (not (element-dynamic? part)) part
            (let* ([k (element-key part)]
                   [b (resolve part (and previous (hashtable-ref previous k #f)))])
              (hashtable-set! children k b)
              (branch-result b))))
      (unless (element? raw) (error 'memo "expected one UI element" key))
      (let* ([base (if (eq? (element-kind raw) 'memo) (child raw) raw)]
             [parts (if (element-dynamic? base)
                        (map child (element-children base)) (element-children base))]
             [result (cond
                       [(and same (not (eq? (element-kind raw) 'memo))
                             (for-all eq? parts (element-children (branch-result prior))))
                        (branch-result prior)]
                       [(and (null? parts) (not cell)) base]
                       [else (make-element key (element-kind base)
                               (if (pair? opts) (append opts (element-options base)) (element-options base))
                               parts)])])
        (make-branch key inputs cell raw opts result children))))

  (define-syntax with-modifiers
    (syntax-rules ()
      [(_ () el) el]
      [(_ ([modifier arg ...] more ...) el)
       (modifier arg ... (with-modifiers (more ...) el))]))

  (define-syntax for
    (syntax-rules ()
      [(_ (parent arg ...) ([x xs] [y ys] ...) body more ...)
       (apply parent arg ... (map (lambda (x y ...) body more ...) xs ys ...))]))

  ;; A component is a procedure. Its returned element owns the key, with
  ;; no extra wrapper node or implicit state. Only omitted defaults run.
  (define-syntax define-component
    (lambda (form)
      (syntax-case form ()
        [(_ (name arg ...) body more ...)
         (identifier? #'name)
         (let loop ([args (syntax->list #'(arg ...))] [params '()] [clauses '()])
           (with-syntax ([(param ...) (reverse params)] [(clause ...) (reverse clauses)])
             (if (null? args)
                 #'(define-owner name
                     (rec invoke
                       (case-lambda
                         clause ...
                         [(param ...)
                          (let ([result (with-owner name (let () body more ...))])
                            (unless (element? result)
                              (assertion-violation 'name "expected a UI element" result))
                            result)])))
                 (syntax-case (car args) ()
                   [id (and (identifier? #'id) (null? clauses))
                    (loop (cdr args) (cons #'id params) clauses)]
                   [(id default) (identifier? #'id)
                    (loop (cdr args) (cons #'id params)
                          (cons #'[(param ...) (invoke param ... default)] clauses))]
                   [_ (syntax-violation 'define-component
                        "expected required arguments followed by [argument default] pairs"
                        form (car args))]))))])))

  (define (option el key default)
    (let ([entry (assq key (element-options el))]) (if entry (cdr entry) default)))
  (define (with el key value)
    (make-element (element-key el) (element-kind el)
      (cons (cons key value) (element-options el)) (element-children el)))
  (define (size w h el) (with (with el 'width w) 'height h))
  (define (keyed key el)
    (unless (or (string? key) (symbol? key) (and (integer? key) (exact? key)))
      (error 'keyed "expected a string, symbol or exact integer" key))
    (make-element key (element-kind el) (element-options el) (element-children el)))
  (define (disabled flag el) (with el 'disabled flag))
  (define (inert flag el) (with el 'inert (and flag #t)))
  (define (clip-children el) (with el 'clip-children #t))
  (define (selected flag el) (with el 'selected flag))
  (define-painter (paint painter el) painter #f (with el 'paint painter))
  (define (gestures handler el) (with el 'gestures handler))
  (define (autofocus el) (with el 'autofocus #t))
  (define (on-submit message el) (with el 'submit message))
  (define (on-back message el) (with el 'back message))
  (define (on-wheel proc el) (with el 'wheel proc))
  (define (constrain-like child el)
    (size (option child 'width #f) (option child 'height #f) el))
  (define (inherit-actions base el)
    (fold-left (lambda (page option-key)
                 (let ([v (option base option-key #f)]) (if v (with page option-key v) page)))
               el '(back wheel)))
  (define (root-option tree key)
    (and (tree-root tree) (option (node-el (tree-root tree)) key #f)))
  (define (back-message tree) (and (not (modal-closing? tree)) (root-option tree 'back)))
  (define (themed theme el)
    (unless (t:theme? theme) (error 'themed "expected a theme" theme))
    (with el 'theme theme))
  (define (type-style name el)
    (t:type-size t:night name)
    (with el 'type name))
  ;; Keep overrides on the element. Resolve tokens against the inherited
  ;; theme during layout and painting, including after a theme switch.
  (define (typography size weight color el)
    (when size
      (if (symbol? size) (t:type-size t:night size)
          (unless (and (finite-real? size) (<= 1 size 1024))
            (error 'typography "invalid font size" size))))
    (unless (memq weight '(#f normal medium semibold bold))
      (error 'typography "unknown font weight" weight))
    (when color
      (unless (or (eq? color 'primary) (and (fixnum? color) (<= 0 color #xffffff)))
        (t:color t:night color)))
    (let* ([el (if size (with el 'font-size size) el)]
           [el (if weight (with el 'font-weight weight) el)])
      (if color (with el 'text-color color) el)))
  (define (corner-radius radius el)
    (if (symbol? radius) (t:radius t:night radius)
        (unless (and (finite-real? radius) (>= radius 0))
          (error 'corner-radius "invalid radius" radius)))
    (with el 'radius radius))
  (define-control (surface key finish padding child)
    (unless (memq finish '(solid glass)) (error 'surface "expected solid or glass" finish))
    (with (group key 'surface (list padding) (list child)) 'finish finish))
  (define (check-curve who curve)
    (cond [(symbol? curve) (t:motion t:night curve)]
          [(and curve (not (m:curve? curve))) (error who "expected a motion token, curve or #f" curve)]))
  (define (resolve-curve theme curve)
    (if (symbol? curve) (t:motion theme curve) curve))
  (define (transition curve el)
    (check-curve 'transition curve)
    (with el 'transition curve))
  (define (enter-from dx dy curve el)
    (unless (and (real? dx) (finite? dx) (real? dy) (finite? dy))
      (error 'enter-from "expected finite coordinates" dx dy))
    (with (transition curve el) 'entry (cons dx dy)))
  ;; The same keyed child owns the geometry on both paths. A hidden first
  ;; mount has no entry animation, and closing drops input immediately.
  (define-syntax slide
    (lambda (form)
      (syntax-case form ()
        [(_ visible? [x y entering] [off-x off-y leaving] child)
         #'(let* ([shown visible?] [left x] [top y] [hidden-x off-x] [hidden-y off-y]
                  [curve (if shown entering leaving)] [el child])
             (unless (for-all (lambda (n) (and (real? n) (finite? n)))
                              (list left top hidden-x hidden-y))
               (error 'slide "expected finite coordinates"))
             (with (if shown
                       (enter-from (- hidden-x left) (- hidden-y top) curve (offset left top el))
                       (inert #t (transition curve (offset hidden-x hidden-y el))))
                   'slide (if shown 'open 'closed)))]
        [_ (syntax-violation 'slide "expected visible? [x y enter-curve] [x y exit-curve] element" form)])))
  (define-record-type edge-motion (fields kind edge curve))
  (define (edge-spec who edge curve)
    (unless (memq edge '(top right bottom left))
      (error who "expected top, right, bottom or left" edge))
    (check-curve who curve)
    (make-edge-motion who edge curve))
  (define (slide-in edge curve) (edge-spec 'slide-in edge curve))
  (define (slide-out edge curve) (edge-spec 'slide-out edge curve))
  (define-syntax presence
    (syntax-rules ()
      [(_ key visible? entering leaving child)
       (let* ([id key] [open? visible?] [enter entering] [exit leaving])
         (make-presence id enter exit (and open? child)))]))
  (define (make-presence key enter exit child)
    (unless (and (edge-motion? enter) (eq? (edge-motion-kind enter) 'slide-in)
                 (edge-motion? exit) (eq? (edge-motion-kind exit) 'slide-out))
      (error 'presence "expected slide-in and slide-out"))
    (with (group key 'stack '(left start) (if child (list child) '()))
          'presence (cons enter exit)))
  (define (shared key el)
    (unless (or (string? key) (symbol? key) (fixnum? key))
      (error 'shared "expected a string, symbol or integer identity" key))
    (with el 'shared key))
  (define (offset dx dy el) (with el 'offset (cons dx dy)))
  (define (at x y width height el) (offset x y (size width height el)))
  (define (animate name goal curve el)
    (check-curve 'animate curve)
    (unless (symbol? name) (error 'animate "expected a channel name" name))
    (let ([channels (option el 'channels '())])
      (when (assq name channels) (error 'animate "duplicate channel" name))
      (with el 'channels (cons (list name goal curve) channels))))
  (define (group key role args children)
    (make-element key role (list (cons 'args args)) children))
  (define-control (row key gap align . children) (group key 'row (list gap align) children))
  (define-control (column key gap align . children) (group key 'column (list gap align) children))
  (define-control (matrix key columns gap children)
    (group key 'matrix (list columns gap) children))
  (define-control (stack key horizontal vertical . children)
    (group key 'stack (list horizontal vertical) children))
  (define-control (inset key padding child) (group key 'inset (list padding) (list child)))
  (define (leaf key role name value action)
    (unless (and (string? name) (or (memq role '(canvas spacer backdrop skeleton)) (> (string-length name) 0)))
      (error role "expected a nonempty accessible name" name))
    (make-element key role
      (list (cons 'name name) (cons 'value value) (cons 'action action)) '()))
  (define-control (backdrop key dim?) (leaf key 'backdrop "" dim? #f))
  (define (platform-element key provider settings dock?)
    (unless (and (string? provider) (positive? (string-length provider)) (string? settings)
                 (<= (string-length provider) 128) (<= (string-length settings) 8192))
      (error 'native-view "expected provider and settings strings" key))
    (keyed key (make-element key 'native-view (list (cons 'value (list provider settings dock?))) '())))
  (define-control (native-view key provider settings)
    (platform-element key provider settings #f))
  (define-control (native-dock key provider settings)
    (size 0 0 (platform-element key provider settings #t)))
  (define-control (label key name) (leaf key 'label name #f #f))
  (define-control (button key name message) (leaf key 'button name #f message))
  (define-control (text-button key name message)
    (with (button key name message) 'text-button #t))
  (define (node-text-button? n) (option (node-el n) 'text-button #f))
  (define-control (checkbox key name checked? message)
    (unless (boolean? checked?) (error 'checkbox "expected a boolean" checked?))
    (leaf key 'checkbox name checked? message))
  (define-control (checkmark key name checked? message)
    (with (checkbox key name checked? message) 'icon 'check))
  (define-control (icon-button key icon name message)
    (unless (or (memq icon '(star plus close)) (and (string? icon) (positive? (string-length icon))))
      (error 'icon-button "expected star, plus, close or an SVG asset" icon))
    (let ([label (or name (case icon
                            [(star) "Favorite"] [(plus) "Add"] [(close) "Close"]
                            [else (error 'icon-button "supply an accessible name for an asset" icon)]))])
      (with (button key label message) 'icon icon)))
  (define-control (switch key name checked? message)
    (unless (boolean? checked?) (error 'switch "expected a boolean" checked?))
    (animate 'toggle (if checked? 1 0) (m:tween .16 'ease-out)
      (leaf key 'switch name checked? message)))
  (define-control radio
    (case-lambda
      [(key name checked? message) (radio key name checked? message #f)]
      [(key name checked? message group)
       (unless (boolean? checked?) (error 'radio "expected a boolean" checked?))
       (with (leaf key 'radio name checked? message) 'radio-group group)]))
  (define-control (choice key name text expanded? message)
    (unless (and (string? text) (boolean? expanded?))
      (error 'choice "expected a value label and expanded flag"))
    (selected expanded? (leaf key 'choice name text message)))
  (define (finite-real? x) (and (real? x) (finite? (inexact x))))
  (define-control (slider key name value low high step change)
    (unless (and (for-all finite-real? (list value low high step))
                 (< low high) (<= low value high) (positive? step) (procedure? change))
      (error 'slider "expected a finite value within the range, positive step and change procedure"))
    (with (leaf key 'slider name value change) 'range (list low high step)))
  (define (slider-preview preview el)
    (unless (and (procedure? preview) (eq? (element-kind el) 'slider))
      (error 'slider-preview "expected a preview callback and a slider"))
    (with el 'preview preview))
  (define-control (progress-bar key name fraction)
    (unless (and (finite-real? fraction) (<= 0 fraction 1))
      (error 'progress-bar "expected a fraction between zero and one" fraction))
    (with (leaf key 'progress name fraction #f) 'range '(0 1 0)))
  (define (accessible-name name el)
    (unless (and (string? name) (positive? (string-length name)))
      (error 'accessible-name "expected a nonempty name"))
    (with el 'accessible-name name))
  (define (tooltip hint el)
    (unless (and (string? hint) (positive? (string-length hint)))
      (error 'tooltip "expected a nonempty hint"))
    (with el 'tooltip hint))
  (define (node-hint n) (option (node-el n) 'tooltip #f))
  (define (node-accessible-name n)
    (let ([name (option (node-el n) 'accessible-name (node-name n))])
      (if (node-hint n) (string-append name ". " (node-hint n)) name)))
  (define-control (placeholder key) (leaf key 'skeleton "" #f #f))
  (define (node-range n) (option (node-el n) 'range #f))
  (define (slider-track n)
    (let* ([b (node-bounds n)] [inset (min 16 (/ (l:width b) 2))])
      (l:bounds (+ (l:x b) inset) (+ (l:y b) (* (l:height b) .7) -2)
                (- (l:width b) (* 2 inset)) 4)))
  (define-control (field key name text on-change)
    (unless (and (string? text) (procedure? on-change))
      (error 'field "expected text and a message constructor"))
    (leaf key 'field name text on-change))
  (define (field-content leading trailing el)
    (define (slot key child)
      (and child (clip-children (stack key 'center 'center child))))
    (unless (and (eq? (element-kind el) 'field)
                 (or (not leading) (element? leading)) (or (not trailing) (element? trailing)))
      (error 'field-content "expected leading and trailing elements or #f and a field"))
    (make-element (element-key el) 'field (element-options el)
      (filter values (list (slot 'leading leading) (slot 'trailing trailing)))))
  (define-control (text-area key name text on-change)
    (with (field key name text on-change) 'multiline #t))
  (define (input-mode mode el)
    (unless (and (eq? (element-kind el) 'field) (memq mode '(text password number email))
                 (or (not (option el 'multiline #f)) (eq? mode 'text)))
      (error 'input-mode "expected a field and a compatible input mode" mode))
    (with el 'input-mode mode))
  (define (validation-error message el)
    (unless (and (eq? (element-kind el) 'field)
                 (or (not message) (and (string? message) (positive? (string-length message)))))
      (error 'validation-error "expected a field and a nonempty error message or #f"))
    (with el 'error message))
  (define (direction value el)
    (unless (memq value '(ltr rtl auto)) (error 'direction "expected ltr, rtl or auto" value))
    (with el 'direction value))
  (define (node-input-mode n) (option (node-el n) 'input-mode 'text))
  (define (node-error n) (option (node-el n) 'error #f))
  (define (node-multiline? n) (option (node-el n) 'multiline #f))
  (define-painter (canvas key painter) painter #t (with (leaf key 'canvas "" #f #f) 'paint painter))
  (define-control (spacer key) (leaf key 'spacer "" #f #f))

  (define (length-value? v) (and (real? v) (finite? (inexact v)) (>= v 0)))
  (define-control scroll-view
    (case-lambda
      [(key content) (scroll-view key 'vertical content)]
      [(key axis content)
       (unless (and (memq axis '(horizontal vertical)) (element? content))
         (error 'scroll-view "expected an axis and one child"))
       (with (group key 'scroll '() (list content)) 'axis axis)]))

  ;; Fixed extents give constant-time jumps. Building a new description
  ;; indexes a list once. A vector is already indexed, even for large data.
  (define-record-type estimate (fields height revision))
  (define estimated-height
    (case-lambda
      [(height) (estimated-height height #f)]
      [(height revision)
       (unless (and (length-value? height) (>= height 1))
         (error 'estimated-height "expected a positive height of at least one unit"))
       (make-estimate height revision)]))
  (define-record-type source (fields items key render extent measure wide?))
  (define-control lazy-column
    (case-lambda
      [(key items key-of render) (lazy-column key items key-of render 56)]
      [(key items key-of render extent)
       (unless (and (or (vector? items) (list? items)) (procedure? key-of)
                    (procedure? render) (or (estimate? extent) (and (length-value? extent) (positive? extent))))
         (error 'lazy-column "expected items, key and row procedures and a positive row height"))
       (with (group key 'lazy-column '() '()) 'source
         (make-source (if (vector? items) items (list->vector items)) key-of (keep-owner render)
                      (if (estimate? extent) (estimate-height extent) extent)
                      (and (estimate? extent) extent)
                      (and (estimate? extent) (logbit? 2 (procedure-arity-mask render))
                           (not (logbit? 1 (procedure-arity-mask render))))))]))
  (define (request who amount token el)
    (unless (and (memq (element-kind el) '(scroll lazy-column))
                 (real? amount) (finite? (inexact amount)))
      (error who "expected a finite offset and a scrollable element"))
    (with el 'request (list who amount token)))
  (define (scroll-to amount token el) (request 'scroll-to amount token el))
  (define (scroll-by amount token el) (request 'scroll-by amount token el))

  (define-record-type node
    (fields id el destination enabled? inert? (mutable children) curve theme
            (mutable raw) (mutable geometry) (mutable channels)
            parents lane window direction frame clip indicator index))
  (define (horizontal? n) (eq? 'horizontal (option (node-el n) 'axis #f)))
  (define (scroll-position n) (s:position (node-lane n)))
  (define (scroll-limit n) (s:limit (node-lane n)))
  (define (scrollable? n) (and (node-lane n) (positive? (scroll-limit n))))
  (define (span b horizontal?) ((if horizontal? l:width l:height) b))
  (define (origin b horizontal?) ((if horizontal? l:x l:y) b))
  ;; A slide owns a local coordinate system. Resolve its current origin
  ;; at sample time, including nested slides. Scroll offsets are applied
  ;; separately, once per viewport, even if a slide is inside a list.
  (define (frame-shift box frame sign)
    (if (not frame) box
        (let loop ([p frame] [x (l:x box)] [y (l:y box)])
          (if p
              (let ([b (lab:bounds p (node-raw p))])
                (loop (node-frame p) (+ x (* sign (l:x b))) (+ y (* sign (l:y b)))))
              (l:bounds x y (l:width box) (l:height box))))))
  (define (node-bounds n)
    (let ([box (frame-shift (lab:bounds n (node-raw n)) (node-frame n) 1)])
      (if (null? (node-parents n)) box
          (let loop ([parents (node-parents n)] [x (l:x box)] [y (l:y box)])
            (if (null? parents) (l:bounds x y (l:width box) (l:height box))
                (let* ([p (car parents)] [d (scroll-position p)])
                  (if (horizontal? p)
                      (loop (cdr parents) (- x d) y)
                      (loop (cdr parents) x (- y d)))))))))
  (define (intersect a b)
    (define (size horizontal?)
      (let ([x (origin a horizontal?)] [y (origin b horizontal?)])
        ;; Fractional DPI can put an exact row boundary a few ulps past
        ;; the viewport. Never round this sliver up to a whole native pixel.
        (let ([extent (- (min (+ x (span a horizontal?)) (+ y (span b horizontal?))) (max x y))])
          (if (< extent 1e-7) 0 extent))))
    (l:bounds (max (l:x a) (l:x b)) (max (l:y a) (l:y b)) (size #t) (size #f)))
  (define (node-visible-bounds n)
    ;; Resolve clips at sample time. Clipping is independent of scrolling
    ;; and must never introduce a scroll lane or consume a gesture.
    (let loop ([box (fold-left (lambda (b p) (intersect b (node-bounds p)))
                       (node-bounds n) (node-parents n))]
               [clip (node-clip n)])
      (if clip (loop (intersect box (node-bounds clip)) (node-clip clip)) box)))
  (define (visible? n)
    (let ([b (node-visible-bounds n)]) (and (positive? (l:width b)) (positive? (l:height b)))))
  (define (animated n name)
    (let ([entry (assq name (node-channels n))])
      (unless entry (error 'animated "unknown channel" name))
      (lab:channel n name (m:value (cdr entry)))))
  (define (backdrop-level n)
    (if (assq 'dimming (node-channels n)) (l:clamp (animated n 'dimming) 0 1) 1))
  (define (root-animation tree name)
    (unless (tree-root tree) (error 'root-animation "empty tree" name))
    (animated (tree-root tree) name))
  (define (element-type el)
    (option el 'type (if (eq? (element-kind el) 'label) 'body 'control)))
  (define (node-type n) (element-type (node-el n)))
  (define (element-font-size el theme)
    (let ([v (option el 'font-size (element-type el))])
      (if (symbol? v) (t:type-size theme v) v)))
  (define (node-font-size n) (element-font-size (node-el n) (node-theme n)))
  (define (node-font-weight n) (option (node-el n) 'font-weight 'normal))
  (define (node-text-color n)
    (let ([v (option (node-el n) 'text-color (if (eq? (node-type n) 'caption) 'muted 'text))])
      (if (symbol? v) (t:color (node-theme n) (if (eq? v 'primary) 'accent v)) v)))
  (define (node-radius n)
    (let ([v (option (node-el n) 'radius (if (eq? (node-role n) 'surface) 'panel 'control))])
      (if (symbol? v) (t:radius (node-theme n) v) v)))
  (define (node-icon n) (option (node-el n) 'icon #f))
  (define (node-finish n) (option (node-el n) 'finish #f))
  (define (node-key n) (element-key (node-el n)))
  (define (node-role n) (element-kind (node-el n)))
  (define (node-name n) (option (node-el n) 'name ""))
  (define (raw-value n) (option (node-el n) 'value #f))
  (define (node-value n)
    (let ([v (raw-value n)])
      (if (eq? (node-input-mode n) 'password)
          (make-string (txt:grapheme-count v) #\•) v)))
  (define (node-selected? n) (option (node-el n) 'selected #f))
  (define (native-visible? tree n)
    (and (node-enabled? n) (not (node-inert? n)) (not (hidden-source? tree n))
         (not (modal-closing? tree))))
  (define (hidden-source? tree n)
    (and (node-inert? n)
         (let ([key (option (node-el n) 'shared #f)])
           (and key (exists (lambda (item)
                              (and (not (node-inert? item))
                                   (equal? key (option (node-el item) 'shared #f))))
                            (nodes tree))))))
  (define (node-painter n) (option (node-el n) 'paint #f))
  (define (control? n) (memq (node-role n) '(button checkbox field switch radio slider choice)))
  (define (available? n)
    (and n (node-enabled? n) (not (node-inert? n)) (positive? (l:width (node-bounds n)))
         (positive? (l:height (node-bounds n)))))
  (define-record-type (tree new-tree tree?)
    (fields (mutable root) (mutable flat) (mutable serial)
            (mutable focus) (mutable hover) (mutable capture)
            editor (mutable pointer)
            (mutable moving) (mutable reduced?) (mutable keyboard?)
            (mutable area) (mutable scrolls) (mutable revision) (mutable dragging)
            (mutable components) (mutable epoch) (mutable edge) (mutable thumb)))
  (define (make-tree) (new-tree #f '() 0 #f #f #f (e:make-editor) #f '() #f #f #f '() 0 #f #f -1 #f #f))
  (define (forget-components! tree)
    (tree-components-set! tree #f)
    (tree-epoch-set! tree -1))
  (define (component-cells tree)
    (define cells '())
    (define (visit b)
      (when b
        (when (branch-cell b) (set! cells (cons (branch-cell b) cells)))
        (when (branch-children b) (vector-for-each visit (hashtable-values (branch-children b))))))
    (visit (tree-components tree))
    (for-each
      (lambda (n)
        (let ([row (option (node-el n) 'row-branch #f)])
          (when row (visit row))))
      (nodes tree))
    (reverse cells))
  (define (focus-visible? tree) (and (tree-focus tree) (tree-keyboard? tree)))
  (define (interaction tree n)
    (let ([id (node-id n)] [capture (tree-capture tree)])
      (cond [(not (node-enabled? n)) 'disabled]
            [(node-inert? n) 'idle]
            [(and capture (not (cadddr capture)) (eqv? id (car capture))) 'pressed]
            [(and (focus-visible? tree) (eqv? id (tree-focus tree))) 'focus]
            [(eqv? id (tree-hover tree)) 'hover]
            [else 'idle])))
  (define nodes tree-flat)
  (define (cursor tree) (e:cursor (tree-editor tree)))
  (define (composition tree)
    (let* ([ed (tree-editor tree)] [s (e:composition ed)])
      (if (e:secret? ed) (make-string (txt:grapheme-count s) #\•) s)))
  (define (selection tree) (e:selection (tree-editor tree)))
  (define (selected-text tree) (e:selected-text (tree-editor tree)))
  (define (semantics tree)
    (filter (lambda (n) (and (not (node-inert? n))
                             (or (control? n) (scrollable? n) (memq (node-role n) '(label progress)))
                             (visible? n))) (nodes tree)))
  (define (find-id tree id)
    (and id (find (lambda (n) (= (node-id n) id)) (nodes tree))))
  (define (focused tree) (find-id tree (tree-focus tree)))
  (define (focus-within? tree n)
    (let ([id (tree-focus tree)])
      (and id (let loop ([part n])
                (or (= id (node-id part)) (exists loop (node-children part)))))))
  (define (hovered tree) (find-id tree (tree-hover tree)))
  (define (pressed tree)
    (let ([p (tree-capture tree)])
      (and p (not (cadddr p)) (find-id tree (car p)))))
  (define (tracking-position? tree)
    (or (tree-dragging tree)
        (let ([p (tree-capture tree)])
          (and p (cadddr p)
               (let ([n (find-id tree (car p))])
                 (and n (option (node-el n) 'preview #f)))))))
  (define (active-tooltip tree)
    (let ([n (or (pressed tree) (and (focus-visible? tree) (focused tree)) (hovered tree))])
      (and (available? n) (visible? n) (node-hint n) (cons n (node-hint n)))))
  (define (sync-editor! tree n new?)
    (let ([ed (tree-editor tree)])
      (if (and n (eq? (node-role n) 'field))
          (e:sync! ed (raw-value n) (eq? (node-input-mode n) 'password) (node-multiline? n) new?)
          (e:sync! ed "" #f #f #t))))
  (define (focus! tree n)
    (unless (eq? (focused tree) n)
      (tree-focus-set! tree (and n (node-id n)))
      (sync-editor! tree n #t)))

  (define (spacing theme n) (if (symbol? n) (t:space theme n) n))
  (define (default-height el theme)
    (define (line-height) (ceiling (* 1.5 (element-font-size el theme))))
    (case (element-kind el)
      [(label) (max 32 (line-height))]
      [(slider) (max 64 (+ 40 (t:type-size theme 'body)))]
      [(button checkbox field switch radio choice progress)
       (+ (max (t:space theme (if (eq? (element-kind el) 'field) 'field 'control))
               (+ (* (if (option el 'multiline #f) 5 1) (line-height)) (* 2 (t:space theme 'ring))))
          (if (option el 'error #f) (ceiling (* 1.6 (t:type-size theme 'caption))) 0))]
      [else #f]))
  ;; Eager viewports measure along the scrolling axis only. Explicit sizes
  ;; win. Unconstrained spacers use the leftover part of the viewport.
  (define (measure-content el inherited horizontal?)
    (let* ([theme (option el 'theme inherited)] [kind (element-kind el)]
           [explicit (option el (if horizontal? 'width 'height) #f)]
           [args (option el 'args '())]
           [sizes (lambda () (map (lambda (e) (measure-content e theme horizontal?))
                                  (element-children el)))])
      (cond [(length-value? explicit) explicit]
            [(and (not horizontal?) (default-height el theme)) => values]
            [(memq kind '(inset surface)) (+ (* 2 (spacing theme (car args))) (car (sizes)))]
            [(eq? kind (if horizontal? 'row 'column))
             (let ([xs (sizes)])
               (+ (apply + xs) (* (max 0 (- (length xs) 1)) (spacing theme (car args)))))]
            [(memq kind '(row column stack)) (apply max 0 (sizes))]
            [else 0])))
  ;; Resolve logical edges once for layout. Padding belongs to the scrolling
  ;; content, so it never shrinks the viewport or creates accessible rows.
  (define content-padding
    (case-lambda
      [(pad el) (content-padding pad pad pad pad el)]
      [(start top end bottom el)
       (unless (and (memq (element-kind el) '(scroll lazy-column))
                    (for-all length-value? (list start top end bottom)))
         (error 'content-padding "expected nonnegative edges and a viewport"))
       (with el 'padding (list start top end bottom))]))
  (define (scroll-indicators mode el)
    (unless (and (memq mode '(auto always never))
                 (memq (element-kind el) '(scroll lazy-column)))
      (error 'scroll-indicators "expected auto, always or never and a viewport"))
    (with el 'indicators mode))
  (define (padding el) (option el 'padding '(0 0 0 0)))
  (define (source-length src) (vector-length (source-items src)))
  (define (source-window el lane height index)
    (let* ([src (option el 'source #f)] [h (source-extent src)]
           [start (- (min (s:limit lane) (max 0 (s:position lane))) (cadr (padding el)))])
      (define (bound i) (max 0 (min i (source-length src))))
      (if index
          (cons (bound (- (h:locate index start) 2))
                (bound (+ 3 (h:locate index (+ start height)))))
          (cons (bound (- (exact (floor (/ start h))) 2))
                (bound (+ 2 (exact (ceiling (/ (+ start height) h)))))))))
  (define (make-scroll-lane el old box theme interactive?)
    (and (memq (element-kind el) '(scroll lazy-column))
      (let* ([src (option el 'source #f)] [x? (eq? 'horizontal (option el 'axis #f))]
             [length (if src (* (source-extent src) (source-length src))
                         (measure-content (car (element-children el)) theme x?))]
             [pad (padding el)]
             [extra (if x? (+ (car pad) (caddr pad)) (+ (cadr pad) (cadddr pad)))]
             [end (max 0 (- (+ length extra) (span box x?)))]
             [lane (s:resize (and old (eq? (horizontal? old) x?) (node-lane old)) end)]
             [cmd (option el 'request #f)]
             [prev (and old (option (node-el old) 'request #f))])
        (cond
          [(and cmd (or (not prev) (not (equal? (caddr cmd) (caddr prev)))))
           (let ([next (s:make-lane end)])
             (s:jump! next (+ (cadr cmd) (if (eq? 'scroll-by (car cmd)) (s:position lane) 0)))
             next)]
          [(not interactive?)
           (let ([next (s:make-lane end)]) (s:jump! next (s:position lane)) next)]
          [else lane]))))

  (define (content-box n)
    (let ([b (node-destination n)] [x? (horizontal? n)] [d (scroll-limit n)])
      (let ([p (padding (node-el n))] [rtl? (eq? 'rtl (node-direction n))])
        (l:inset (l:bounds (l:x b) (l:y b) (+ (l:width b) (if x? d 0)) (+ (l:height b) (if x? 0 d)))
                 (if rtl? (caddr p) (car p)) (cadr p) (if rtl? (car p) (caddr p)) (cadddr p)))))
  (define (row-builder old src width)
    (let* ([prior (and old (eq? src (option (node-el old) 'source #f)) (node-window old))]
           [existing (and prior (list->vector (node-children old)))]
           [seen (make-hashtable equal-hash equal?)])
      (lambda (i)
          (let* ([item (vector-ref (source-items src) i)]
                 [cached (and prior (<= (car prior) i) (< i (cdr prior))
                              (node-el (vector-ref existing (- i (car prior)))))]
                 [key (if cached (element-key cached) ((source-key src) item))])
            (l:item key #f #f)
            (when (hashtable-contains? seen key) (error 'lazy-column "duplicate row key" key))
            (hashtable-set! seen key #t)
            (let ([before (and cached (option cached 'row-branch #f))])
              (if (and before (not (element-dynamic? (branch-raw before)))
                       (eq? (branch-raw before) (r:peek (branch-cell before))))
                  cached
                  (let* ([b (resolve (memo key #f
                                       (lambda ()
                                         (if (source-wide? src) ((source-render src) item width)
                                             ((source-render src) item)))) before)]
                         [row (branch-result b)])
                    (if (and before (eq? row (branch-result before))) cached
                        (with row 'row-branch b)))))))))
  (define (rows-in range)
    (map (lambda (i) (+ (car range) i)) (iota (- (cdr range) (car range)))))

  (define (content-width el box)
    (let ([p (padding el)]) (max 0 (- (l:width box) (car p) (caddr p)))))
  (define (matching-row src key fallback)
    (define (match? i)
      (and (< i (source-length src))
           (equal? key ((source-key src) (vector-ref (source-items src) i)))))
    (if (match? fallback) fallback
        (let loop ([i 0])
          (cond [(= i (source-length src)) (min i fallback)]
                [(match? i) i]
                [else (loop (+ i 1))]))))
  (define (measured-window el src same box theme dir interactive?)
    (define width (content-width el box))
    (define height (l:height box))
    (define top (cadr (padding el)))
    (define extra (+ top (cadddr (padding el))))
    (define count (source-length src))
    (define old (and same (node-index same) same))
    (define prior (and old (option (node-el old) 'source #f)))
    (define reuse?
      (and old (eq? (source-items src) (source-items prior))
           (= width (content-width (node-el old) (node-destination old)))
           (= (source-extent src) (source-extent prior))
           (equal? (estimate-revision (source-measure src)) (estimate-revision (source-measure prior)))
           (eq? dir (node-direction old)) (equal? theme (node-theme old))))
    (define index (if reuse? (node-index old) (h:create count (source-extent src))))
    (define (limit) (max 0 (- (+ extra (h:offset index count)) height)))
    (define request (option el 'request #f))
    (define prev (and same (option (node-el same) 'request #f)))
    (define explicit? (and request (not (and prev (equal? (caddr request) (caddr prev))))))
    (define prior-lane (and same (node-lane same)))
    (define position (if prior-lane (s:position prior-lane) 0))
    (define target
      (if explicit?
          (+ (cadr request) (if (eq? 'scroll-by (car request)) position 0)) position))
    (define pinned?
      (if explicit? (and (> target 0) (>= target (limit)))
          (and prior-lane (positive? (s:limit prior-lane)) (>= position (s:limit prior-lane)))))
    ;; Preserve the first visible item's local offset. Only search for its
    ;; key when the data vector changed and the old index no longer matches.
    (define old-top (if old (cadr (padding (node-el old))) top))
    (define anchor?
      (and old (not explicit?) (not pinned?) (> target old-top) (positive? count)
           (positive? (source-length prior))))
    (define before (and anchor? (min (- (source-length prior) 1)
                                      (h:locate (node-index old) (- position old-top)))))
    (define anchor
      (cond [(not before) (min count (h:locate index (- target top)))]
            [(eq? (source-items src) (source-items prior)) before]
            [else (matching-row src ((source-key prior) (vector-ref (source-items prior) before)) before)]))
    (define local
      (if before (- position old-top (h:offset (node-index old) before))
          (- target top (h:offset index anchor))))
    (define build (row-builder (and reuse? old) src width))
    (define ready (make-eqv-hashtable))
    (define (position-lane)
      (let* ([end (limit)]
             [offset (if (< anchor count) (min local (max 0 (- (h:height index anchor) 1))) local)]
             [x (if pinned? end (+ top (h:offset index anchor) offset))])
        (if (and prior-lane interactive? (not explicit?))
            (s:reflow prior-lane end (- x position))
            (let ([a (s:make-lane end)]) (s:jump! a x) a))))
    ;; Small rows can reveal additional items. Each pass measures only
    ;; previously unseen rows, stopping when the visible range is covered.
    (let loop ()
      (let* ([a (position-lane)] [range (source-window el a height index)]
             [rows (rows-in range)] [changed? #f])
        (for-each
          (lambda (i)
            (unless (hashtable-contains? ready i)
              (let* ([row (build i)] [actual (measure-content row theme #f)])
                (unless (and (length-value? actual) (>= actual 1))
                  (error 'lazy-column "measured row needs a positive intrinsic height or view/size" i))
                (hashtable-set! ready i row)
                (unless (= actual (h:height index i))
                  (set! changed? #t)
                  (h:record! index i actual))))) rows)
        (if changed? (loop)
            (vector a range index (map (lambda (i) (hashtable-ref ready i #f)) rows))))))

  (define (constraint el inherited)
    (let ([theme (option el 'theme inherited)] [height (assq 'height (element-options el))])
      (l:item (element-key el) (option el 'width (and (option el 'icon #f) (t:space theme 'control)))
              (if height (cdr height) (default-height el theme)))))
  ;; Use the same inner rectangle for editing, IME placement and slot layout.
  ;; Shrink accessories together if necessary to leave room for the caret.
  (define (field-layout el box theme dir)
    (define edge (+ (t:space theme 'ring) 1))
    (define error-height (if (option el 'error #f) (ceiling (* 1.6 (t:type-size theme 'caption))) 0))
    (define inner (l:inset box edge edge edge (+ edge error-height)))
    (define pad (max 0 (- (t:space theme 'md) edge)))
    (define (side key)
      (let ([slot (find (lambda (c) (eq? key (element-key c))) (element-children el))])
        (l:item key
          (if slot
              (let ([w (option (car (element-children slot)) 'width #f)])
                (if (length-value? w) w (t:space theme 'control)))
              pad) #f)))
    (define items (list (side 'leading) (l:item 'edit (l:flex 1 (min 16 (l:width inner)) #f) #f)
                        (side 'trailing)))
    (apply l:row inner 0 'center (if (eq? dir 'rtl) (reverse items) items)))
  (define (field-text-bounds n)
    (unless (eq? (node-role n) 'field) (error 'field-text-bounds "expected a field node"))
    (l:bounds-of (field-layout (node-el n) (node-bounds n) (node-theme n) (node-direction n)) 'edit))
  (define (arrange el bounds theme parents dir)
    (define (aligned value)
      (case value
        [(left) 'start] [(right) 'end]
        [else (if (eq? dir 'rtl) (case value [(start) 'end] [(end) 'start] [else value]) value)]))
    (define (child-constraint child)
      (let* ([axis (and (pair? parents) (if (horizontal? (car parents)) 'row 'column))]
             [field (if (eq? axis 'row) 'width 'height)])
        (if (and (eq? axis (element-kind el))
                 (not (option child field #f))
                 (memq (element-kind child) '(inset surface row column stack)))
            (let ([n (measure-content child theme (eq? axis 'row))])
              (constraint (if (positive? n) (with child field n) child) theme))
            (constraint child theme))))
    (let ([args (option el 'args '())]
          [items (map child-constraint (element-children el))])
      (case (element-kind el)
        [(inset surface)
         (apply l:stack (l:inset bounds (spacing theme (car args))) 'center 'center items)]
        [(row column)
         (apply (if (eq? (element-kind el) 'row) l:row l:column)
                bounds (spacing theme (car args))
                (if (eq? 'column (element-kind el)) (aligned (cadr args)) (cadr args))
                (if (and (eq? dir 'rtl) (eq? 'row (element-kind el))) (reverse items) items))]
        [(field) (field-layout el bounds theme dir)]
        [(matrix) (apply l:grid bounds (car args) (cadr args) dir items)]
        [(stack) (apply l:stack bounds (aligned (car args)) (cadr args) items)]
        [else #f])))

  ;; The layout pass always computes destinations. Only the presentation
  ;; bounds are sampled per frame, shared by painting, semantics and input.
  (define (shift box delta)
    (if delta (l:bounds (+ (l:x box) (car delta)) (+ (l:y box) (cdr delta))
                        (l:width box) (l:height box))
        box))
  (define (components b) (list (l:x b) (l:y b) (l:width b) (l:height b)))
  ;; A clock lives only while a painter requests it. Keep origins per mount
  ;; so a remount, a hidden node or a new key starts from zero.
  (define paint-time (make-thread-parameter #f))
  (define (animation-time key)
    (let ([sample (paint-time)])
      (unless sample (error 'animation-time "expected a UI paint callback"))
      (sample key)))
  (define marquee
    (case-lambda
      [(key overflow) (marquee key overflow 43 1.45)]
      [(key overflow speed hold)
       (unless (and (real? overflow) (finite? overflow))
         (error 'marquee "expected a finite overflow" overflow))
       (and (positive? overflow)
            (let ([time (animation-time (list 'marquee key overflow speed hold))])
              (and time (m:marquee-offset overflow time speed hold))))]))
  (define (make-frame-painter)
    (let ([previous '()])
      (lambda (now reduced? paint)
        (let ([active '()])
          (define (sample key)
            (and (not reduced?)
                 (let* ([seen (assoc key active)]
                        [origin (or seen (assoc key previous) (cons key now))])
                   (unless seen (set! active (cons origin active)))
                   (- now (cdr origin)))))
          (parameterize ([paint-time sample]) (paint))
          (set! previous active)
          (pair? active)))))

  (define (geometry same from box curve slide?)
    (and from curve
         (let* ([tracks (or (and same (node-geometry same)) (map m:at (components from)))]
                [next (if slide?
                          (list (m:retarget (car tracks) (l:x box) curve)
                                (m:retarget (cadr tracks) (l:y box) curve)
                                (m:at (l:width box)) (m:at (l:height box)))
                          (map (lambda (t goal) (m:retarget t goal curve)) tracks (components box)))])
           (and (exists m:moving? next) next))))
  (define (channels same el reduced? theme)
    (map (lambda (spec)
           (let* ([name (car spec)] [goal (cadr spec)]
                  [prior (cond [(and same (assq name (node-channels same))) => cdr]
                               [(and (eq? name 'dimming) (eq? 'backdrop (element-kind el))) (m:at 0)]
                               [else #f])])
             (cons name (if (and prior (not reduced?))
                            (m:retarget prior goal (resolve-curve theme (caddr spec)))
                            (m:at goal)))))
         (option el 'channels '())))
  (define (in-flight? n)
    (or (node-geometry n) (exists (lambda (entry) (m:moving? (cdr entry))) (node-channels n))))
  (define reduced-motion? tree-reduced?)
  (define (scrolling? tree)
    (exists (lambda (n) (s:moving? (node-lane n))) (tree-scrolls tree)))
  (define (animating? tree) (or (pair? (tree-moving tree)) (scrolling? tree) (lab:playing? tree)))
  (define (refresh-scroll! tree)
    (tree-revision-set! tree (+ 1 (tree-revision tree)))
    (if (exists (lambda (n)
                  (let ([range (node-window n)])
                    (and range
                      (not (equal? range
                        (source-window (node-el n) (node-lane n)
                                       (l:height (node-destination n)) (node-index n)))))))
                (tree-scrolls tree))
        (arrange-tree! tree (node-el (tree-root tree)) (tree-area tree) #t)
        (refresh-hover! tree)))
  (define (scroll-to! tree n x)
    (unless (and (memq n (tree-scrolls tree)) (real? x) (finite? (inexact x)))
      (error 'scroll-to! "expected a mounted viewport and a finite offset" x))
    (s:jump! (node-lane n) x)
    (refresh-scroll! tree))
  (define (scroll-by! tree n dx) (scroll-to! tree n (+ (scroll-position n) dx)))
  (define (step-scroll! tree step)
    (when (scrolling? tree)
      (for-each (lambda (n) (let ([a (node-lane n)]) (when (s:moving? a) (step a))))
                (tree-scrolls tree))
      (refresh-scroll! tree)))
  (define (sample! tree step)
    (define moved? #f)
    (define retired? #f)
    ;; Approaching a half-pixel from below can flip rounding on the final
    ;; frame. Settle the shared origin at spring precision without rounding
    ;; individual children or discarding track velocity during reversal.
    (define (origin-value track)
      (let ([x (m:value track)] [end (m:target track)])
        (if (< (abs (- x end)) .0001) end x)))
    (define (sample-node! n)
      (when (node-geometry n)
        (set! moved? #t)
        (let* ([next (map step (node-geometry n))]
               [moving (and (exists m:moving? next) next)])
          (node-geometry-set! n moving)
          (when (and (not moving) (option (node-el n) 'departing #f))
            (set! retired? #t))
          (node-raw-set! n
            (if moving
                (l:bounds (origin-value (car next)) (origin-value (cadr next))
                          (max 0 (m:value (caddr next))) (max 0 (m:value (cadddr next))))
                (node-destination n)))))
      (node-channels-set! n
        (map (lambda (entry) (cons (car entry) (step (cdr entry)))) (node-channels n)))
      (when (and (option (node-el n) 'modal-exit #f) (not (in-flight? n)))
        (set! retired? #t)))
    (for-each sample-node! (tree-moving tree))
    ;; Include the last, settled sample. Painter-only channels do not
    ;; change bounds and can reuse the last accessibility snapshot.
    (when moved? (tree-revision-set! tree (+ 1 (tree-revision tree))))
    (if retired?
        (arrange-tree! tree (node-el (tree-root tree)) (tree-area tree) #t)
        (begin (tree-moving-set! tree (filter in-flight? (tree-moving tree)))
               (refresh-hover! tree)))
    (animating? tree))
  (define (advance! tree dt)
    (unless (and (real? dt) (finite? dt) (>= dt 0))
      (error 'advance! "expected a nonnegative finite interval" dt))
    (when (lab:tick! tree dt)
      (tree-revision-set! tree (+ 1 (tree-revision tree)))
      (refresh-hover! tree))
    (if (and (animating? tree) (> dt 0))
        (begin (step-scroll! tree (lambda (a) (s:advance! a dt)))
               (sample! tree (lambda (t) (m:advance t dt))))
        (animating? tree)))
  (define (set-reduced-motion! tree flag)
    (unless (boolean? flag) (error 'set-reduced-motion! "expected a boolean" flag))
    (when (and flag (not (tree-reduced? tree))) (lab:clear! tree))
    (tree-reduced?-set! tree flag)
    (when (and flag (animating? tree)) (step-scroll! tree s:settle!) (sample! tree m:finish)))

  ;; Match only children under the same surviving parent. Every incarnation
  ;; has a unique ID, including a key removed and later reinserted.
  (define (same-box? a b)
    (and (= (l:x a) (l:x b)) (= (l:y a) (l:y b))
         (= (l:width a) (l:width b)) (= (l:height a) (l:height b))))
  (define (reconcile! tree el area)
    (let* ([old (tree-area tree)]
           [rev (r:epoch)]
           [branch (and (element-dynamic? el) (resolve el (tree-components tree)))]
           [rows? (and (not (= rev (tree-epoch tree))) (exists node-window (tree-scrolls tree)))])
      (arrange-tree! tree (if branch (branch-result branch) el) area rows?)
      (tree-components-set! tree branch)
      (tree-epoch-set! tree rev)
      ;; A soft keyboard can cover the focused field in a scroll view.
      ;; Do this on shrink only, so subsequent drags can scroll away.
      (let ([n (focused tree)])
        (when (and old (< (l:height area) (l:height old)) n (eq? (node-role n) 'field))
          (reveal! tree n)))
      tree))
  ;; The slot stores only the requested child. Its outgoing description
  ;; lives on the mounted node, never in the next model or a global cache.
  (define (presence-layout slot spec same box reduced?)
    (let* ([open? (pair? (element-children slot))]
           [old (and same (pair? (node-children same)) (car (node-children same)))]
           [motion (if open? (car spec) (cdr spec))]
           [curve (edge-motion-curve motion)]
           [source (if open? (car (element-children slot))
                       (and old curve (not reduced?)
                            (or (node-geometry old) (not (option (node-el old) 'departing #f)))
                            (option (node-el old) 'presence-source #f)))])
      (if (not source) slot
          (let* ([offset (option source 'offset '(0 . 0))]
                 [x (car offset)] [y (cdr offset)]
                 [w (l:width box)] [h (l:height box)]
                 [edge (edge-motion-edge motion)]
                 [dx (case edge [(left) (- (or (option source 'width #f) w))]
                                  [(right) w] [else x])]
                 [dy (case edge [(top) (- (or (option source 'height #f) h))]
                                  [(bottom) h] [else y])]
                 [child (slide open? [x y curve] [dx dy curve]
                          (with source 'presence-source source))])
            (make-element (element-key slot) 'stack (element-options slot)
              (list (if open? child (with child 'departing #t))))))))
  (define (departing? n)
    (and (node-inert? n)
         (or (option (node-el n) 'departing #f)
             (and (node-frame n) (departing? (node-frame n))))))
  ;; Keep focus identity and an outgoing panel on this mount, never on a
  ;; shared description. The backdrop has its own channel and no movement.
  ;; The host retains only paintable outgoing children. The model can drop
  ;; the content as soon as the user requests dismissal.
  (define (modal-layer key base content dismiss style dismiss-on-outside?)
    (define page (stack 'page 'start 'start base))
    (define (outside event)
      (and dismiss-on-outside? (eq? 'tap (car event)) dismiss))
    (unless (and (memq style '(dialog sheet left right)) (boolean? dismiss-on-outside?))
      (error 'modal-layer "expected a modal style and boolean outside policy"))
    (with
      (clip-children
        (if content
            (on-back dismiss
              (stack key (if (memq style '(left right)) style 'center)
                (if (eq? style 'sheet) 'end 'center)
                page (gestures outside (backdrop 'scrim #t))
                (gestures (lambda (event) #f)
                  (constrain-like content (stack 'panel 'center 'center content)))))
            (inherit-actions base
              (stack key (if (memq style '(left right)) style 'center)
                (if (eq? style 'sheet) 'end 'center) page))))
      'modal style))
  (define (modal-closing? tree)
    (exists (lambda (n) (option (node-el n) 'modal-exit #f)) (tree-moving tree)))
  (define (modal-layout el same style box theme reduced? focus restore!)
    (define children (element-children el))
    (define open? (pair? (cdr children)))
    (define old (and same (option (node-el same) 'modal #f)
                     (pair? (cdr (node-children same))) (node-children same)))
    (define origin (if old (option (node-el (car old)) 'focus-origin #f) focus))
    (define leaving?
      (and (not open?) old (not reduced?)
           (or (positive? (m:value (cdr (assq 'dimming (node-channels (cadr old))))))
               (and (option (node-el (caddr old)) 'modal-exit #f) (in-flight? (caddr old))))))
    (if (not (or open? leaving?))
        (begin (when (and old origin) (restore! origin)) el)
        (let* ([source (if open? (caddr children) (option (node-el (caddr old)) 'modal-source #f))]
               [layout (l:stack box 'center 'center (constraint source theme))]
               [size (l:bounds-of layout 'panel)]
               [dx (case style [(left) (- (l:width size))] [(right) (l:width size)] [else 0])]
               [dy (case style [(sheet) (l:height size)] [(dialog) 24] [else 0])]
               [page (inert #t (with (car children) 'focus-origin origin))]
               [scrim (animate 'dimming (if open? 1 0) 'move
                        (if open? (cadr children) (inert #t (backdrop 'scrim #t))))]
               [panel (slide open? [0 0 'move] [dx dy 'move] (with source 'modal-source source))])
          (define (layer part)
            (if open? part (with (with part 'departing #t) 'modal-exit #t)))
          (make-element (element-key el) 'stack (element-options el)
            (list page (layer scrim) (layer panel))))))
  (define (arrange-tree! tree el area scrolling?)
    (define restore #f)
    (define (restore! id) (set! restore id))
    (define last-id (tree-serial tree))
    (define prior-field
      (and (tree-focus tree)
           (find (lambda (n) (and (eq? 'field (node-role n)) (pair? (node-children n))
                                  (focus-within? tree n))) (nodes tree))))
    (define serial last-id)
    ;; A shared element borrows geometry only. It never inherits focus,
    ;; node identity or a captured pointer from a different screen.
    (define donors #f)
    (define (donor-box key parents)
      (unless donors
        (set! donors (make-hashtable equal-hash equal?))
        (for-each
          (lambda (n)
            (let ([tag (option (node-el n) 'shared #f)])
              (when (and tag (not (node-inert? n)) (visible? n))
                (hashtable-set! donors tag (and (not (hashtable-contains? donors tag)) (node-bounds n))))))
          (nodes tree)))
      (let ([world (hashtable-ref donors key #f)])
        (and world
          (fold-left
            (lambda (box parent)
              (let ([p (scroll-position parent)])
                (shift box (if (horizontal? parent) (cons p 0) (cons 0 p)))))
            world parents))))
    (define (build el box old enabled? inert? inherited parent-theme parents inherited-dir entry frame clip)
      (let* ([same (and old (equal? (node-key old) (element-key el))
                         (eq? (node-role old) (element-kind el)) old)]
             [theme (option el 'theme parent-theme)]
             [dir (option el 'direction inherited-dir)]
             [tag (option el 'shared #f)]
             [slide (option el 'slide #f)]
             [curve (option el 'transition (or inherited (and tag 'move)))]
             [entry (and (not same) (option el 'entry entry))]
             [box (shift box (option el 'offset #f))]
             [enabled? (and enabled? (not (option el 'disabled #f)))]
             [inert? (or inert? (option el 'inert #f))])
        (if (and same (not scrolling?) (eq? el (node-el same)) (eq? enabled? (node-enabled? same))
                 (eq? frame (node-frame same))
                 (eq? clip (node-clip same))
                 (eq? parents (node-parents same)) (eq? dir (node-direction same)) (eq? inert? (node-inert? same))
                 (eq? theme (node-theme same)) (eq? curve (node-curve same))
                 (same-box? (node-destination same) box))
            same
            (let* ([id (if same (node-id same) (begin (set! serial (+ 1 serial)) serial))]
                   [animate? (and curve (not (reduced-motion? tree))
                                  ;; A settled, hidden panel stays offscreen on resize.
                                  (not (and (eq? slide 'closed) same (not (node-geometry same))
                                            (eq? (option (node-el same) 'slide #f) 'closed))))]
                   [donor (and animate? tag (not inert?) (or (not same) (node-inert? same))
                               (donor-box tag parents))]
                   [from (and animate?
                              (cond [donor (frame-shift donor frame -1)]
                                    [same (node-raw same)]
                                    [entry (shift box entry)]
                                    [else #f]))]
                   [tracks (geometry (and (not donor) same) from box (resolve-curve theme curve) slide)]
                   [src (option el 'source #f)]
                   [interactive? (and enabled? (not inert?))]
                   [measured (and src (source-measure src)
                                  (measured-window el src same box theme dir interactive?))]
                   [index (and measured (vector-ref measured 2))]
                   [lane (if measured (vector-ref measured 0)
                             (make-scroll-lane el same box theme interactive?))]
                   [window (and src (if measured (vector-ref measured 1)
                                        (source-window el lane (l:height box) #f)))]
                   [n (make-node id el box enabled? inert? '() curve theme
                        (cond [(not tracks) box]
                              [slide (l:bounds (l:x from) (l:y from) (l:width box) (l:height box))]
                              [else from]) tracks
                        (channels same el (reduced-motion? tree) theme) parents lane window dir frame clip
                        (and lane (not (eq? (option el 'indicators 'auto) 'never))
                             (or (and same (node-indicator same)) (make-indicator (s:position lane) #f #f))) index)]
                   [child-clip (if (option el 'clip-children #f) n clip)]
                   [chain (if lane (cons n parents) parents)]
                   [previous (make-hashtable equal-hash equal?)])
              (define (place child area)
                ;; A slide moves as one surface. Explicit child transitions
                ;; can still animate within it, independent of its position.
                (build child (if slide (l:bounds (- (l:x area) (l:x box)) (- (l:y area) (l:y box))
                                                (l:width area) (l:height area)) area)
                       (hashtable-ref previous (element-key child) #f)
                       enabled? inert? (and (not slide) curve) theme chain dir
                       (and (not slide) entry) (if slide n frame) child-clip))
              (when same
                (for-each (lambda (n) (hashtable-set! previous (node-key n) n))
                          (node-children same)))
              (node-children-set! n
                (cond
                  [src
                   (let* ([h (source-extent src)] [inner (content-box n)] [rows (rows-in window)]
                          [elements (if measured (vector-ref measured 3)
                                        (map (row-builder same src #f) rows))])
                     (map (lambda (child i)
                            (let ([y (if index (h:offset index i) (* i h))]
                                  [size (if index (h:height index i) h)])
                              (place child (l:bounds (l:x inner) (+ (l:y inner) y)
                                                     (l:width inner) size))))
                          elements rows))]
                  [lane (list (place (car (element-children el)) (content-box n)))]
                  [else
                   (let* ([spec (option el 'presence #f)]
                          [style (option el 'modal #f)]
                          [container
                           (cond [spec (presence-layout el spec same box (reduced-motion? tree))]
                                 [style (modal-layout el same style box theme (reduced-motion? tree)
                                                      (tree-focus tree) restore!)]
                                 [else el])]
                          [layout (arrange container box theme parents dir)]
                          [children (map (lambda (child) (place child (l:bounds-of layout (element-key child))))
                                         (element-children container))])
                     (if (and spec (pair? children) (option (node-el (car children)) 'departing #f)
                              (not (node-geometry (car children))))
                         '() children))]))
              n))))
    (define (flatten n rest) (cons n (fold-right flatten rest (node-children n))))
    (constraint el t:night)
    (let ([root (build el area (tree-root tree) #t #f #f t:night '() 'auto #f #f #f)])
      (tree-root-set! tree root)
      (tree-flat-set! tree (flatten root '()))
      (tree-area-set! tree area)
      (tree-scrolls-set! tree (filter node-lane (nodes tree)))
      (tree-moving-set! tree (filter in-flight? (nodes tree)))
      (lab:mount! tree (tree-reduced? tree) (nodes tree) node-id node-key node-geometry node-channels
                  (lambda (n) (components (node-destination n))))
      (tree-serial-set! tree serial)
      (when (> serial last-id)
        (let ([first (find (lambda (n)
                             (and (> (node-id n) last-id) (control? n) (available? n) (visible? n)
                                  (option (node-el n) 'autofocus #f)))
                           (nodes tree))])
          (when first (focus! tree first)))))
    (when restore
      (let ([target (find-id tree restore)])
        (when (and (available? target) (visible? target)) (focus! tree target))))
    ;; Keyboard activation of an accessory can remove it (for example Clear).
    (when (and prior-field (not (focused tree)))
      (let ([owner (find-id tree (node-id prior-field))])
        (when (available? owner) (focus! tree owner))))
    (let ([n (focused tree)] [p (tree-capture tree)])
      (unless (available? n)
        (tree-focus-set! tree #f)
        (sync-editor! tree #f #t))
      (when (and (available? n) (eq? (node-role n) 'field))
        (sync-editor! tree n #f))
      (when (and p (not (available? (find-id tree (car p)))))
        (tree-capture-set! tree #f)
        (tree-dragging-set! tree #f))
      (when (tree-thumb tree)
        (let ([owner (find-id tree (car (tree-thumb tree)))])
          (unless (and owner (rail owner)) (tree-thumb-set! tree #f))))
      (refresh-hover! tree))
    tree)

  (define (target tree x y)
    ;; A disabled control still blocks hits on controls underneath it.
    (fold-left
      (lambda (hit n)
        (if (and (or (control? n) (scrollable? n) (option (node-el n) 'gestures #f))
                 (l:contains? (node-visible-bounds n) x y))
            (cond [(departing? n) hit]
                  [(available? n) n]
                  [(not (node-inert? n))
                   (find (lambda (p) (and (available? p) (scrollable? p))) (node-parents n))]
                  [else #f])
            hit))
      #f (nodes tree)))

  ;; Resolve indicators through the hit's ancestors. An overlaid panel
  ;; therefore wins over a rail behind it, including in a nested pane.
  (define-record-type indicator (fields (mutable position) (mutable hot?) (mutable fade)))
  (define (rail n)
    (and (node-indicator n) (available? n) (scrollable? n)
      (let* ([b (node-visible-bounds n)] [x? (horizontal? n)]
             [size (span b x?)] [cross (span b (not x?))]
             [length (- size 8)] [limit (scroll-limit n)]
             [thumb (max (min 32 (/ length 2)) (* length (/ size (+ size limit))))]
             [travel (- length thumb)] [start (+ 4 (origin b x?))]
             [offset (* travel (max 0 (min 1 (/ (scroll-position n) limit))))]
             [width (min (t:space (node-theme n) 'indicator) (/ cross 3))]
             [edge (+ (origin b (not x?))
                      (if (and (not x?) (eq? (node-direction n) 'rtl)) 3 (- cross width 3)))])
        (and (> length 8) (> cross 12) (> width 0)
             (list (if x? (l:bounds (+ start offset) edge thumb width)
                          (l:bounds edge (+ start offset) width thumb))
                   start travel)))))
  (define (edge-at hit x y)
    (find (lambda (n)
            (let ([r (rail n)])
              (and r
                   (let* ([x? (horizontal? n)] [b (car r)]
                          [d (- (if x? y x) (origin b (not x?)))])
                     (<= -4 d (+ 4 (span b (not x?))))))))
          (chain hit)))
  (define (refresh-hover! tree)
    (let* ([point (tree-pointer tree)] [hit (and point (apply target tree point))]
           [edge (and hit (apply edge-at hit point))]
           [id (and edge (node-id edge))])
      (unless (eqv? id (tree-edge tree))
        (tree-edge-set! tree id)
        (tree-revision-set! tree (+ 1 (tree-revision tree))))
      (tree-hover-set! tree (and hit (node-id (or edge hit))))))
  (define (move-thumb! tree n x y)
    (let ([r (rail n)] [grab (tree-thumb tree)])
      (when r
        (let ([offset (- (if (horizontal? n) x y) (cadr r) (cdr grab))])
          (scroll-to! tree n (* (scroll-limit n) (/ offset (caddr r))))))))
  (define (grab-thumb! tree n x y)
    (let* ([b (car (rail n))] [x? (horizontal? n)] [len (span b x?)]
           [d (- (if x? x y) (origin b x?))])
      (tree-thumb-set! tree (cons (node-id n) (if (<= 0 d len) d (/ len 2))))
      (move-thumb! tree n x y)))
  (define (indicator-opacity tree n)
    (let* ([s (node-indicator n)] [pos (scroll-position n)] [id (node-id n)]
           [hot? (or (eq? 'always (option (node-el n) 'indicators #f))
                     (eqv? id (tree-edge tree))
                     (and (tree-thumb tree) (eqv? id (car (tree-thumb tree)))))]
           [moved? (not (= pos (indicator-position s)))])
      (when (or moved? (and (not hot?) (indicator-hot? s)))
        (indicator-fade-set! s (list 'indicator id pos (indicator-hot? s))))
      (indicator-hot?-set! s hot?)
      (indicator-position-set! s pos)
      (cond [hot? 1]
            [(reduced-motion? tree) (indicator-fade-set! s #f) (if (eqv? id (tree-dragging tree)) 1 0)]
            [(indicator-fade s)
             (let ([dt (animation-time (indicator-fade s))])
               (cond [(or (not dt) (>= dt .85)) (indicator-fade-set! s #f) 0]
                     [else (min 1 (/ (- .85 dt) .2))]))]
            [else 0])))
  ;; Flush immediately after the viewport's descendants, before the next
  ;; sibling. Indicators add neither layout children nor accessibility nodes.
  (define (make-indicator-painter tree draw)
    (let ([pending '()])
      (lambda (next)
        (let loop ()
          (when (and (pair? pending) (not (and next (memq (car pending) (node-parents next)))))
            (let* ([n (car pending)] [r (rail n)])
              (when r
                (let ([alpha (indicator-opacity tree n)])
                  (when (positive? alpha) (draw n (car r) alpha)))))
            (set! pending (cdr pending))
            (loop)))
        (when (and next (node-indicator next))
          (set! pending (cons next pending))))))

  (define (chain n)
    (cond [(not n) '()]
          [(node-lane n) (cons n (node-parents n))]
          [else (node-parents n)]))
  (define (can-scroll? n amount)
    (if (positive? amount) (< (scroll-position n) (scroll-limit n)) (> (scroll-position n) 0)))
  (define (pick-axis candidates x? amount)
    (let ([matching (filter (lambda (p)
                              (and (available? p) (scrollable? p) (eq? x? (horizontal? p))))
                            candidates)])
      (or (find (lambda (p) (can-scroll? p amount)) matching)
          (and (pair? matching) (car matching)))))
  (define (wheel! tree dy dx point)
    (define candidates
      (if point (chain (apply target tree point))
          (if (focused tree) (chain (focused tree)) (tree-scrolls tree))))
    (let* ([x? (> (abs dx) (abs dy))]
           [v (if x? dx dy)]
           [n (or (pick-axis candidates x? (- v))
                  (and (not x?) (pick-axis candidates #t (- v))))])
      (if (and n (not (zero? v)))
          (let* ([src (option (node-el n) 'source #f)]
                 [step (if src (min 144 (* 2 (source-extent src))
                                    (* .875 (l:height (node-bounds n)))) 44)]
                 [delta (* (- v) step)])
            ;; Precision devices already stream fractional movement.
            (if (and src (integer? v) (not (reduced-motion? tree)))
                (begin (s:wheel! (node-lane n) delta) (refresh-scroll! tree))
                (scroll-by! tree n delta))
            #f)
          (let ([handler (and (not (modal-closing? tree)) (root-option tree 'wheel))])
            (and handler
                 (if (and point (logbit? 3 (procedure-arity-mask handler))
                          (not (logbit? 1 (procedure-arity-mask handler))))
                     (handler dy (car point) (cadr point))
                     (and (logbit? 1 (procedure-arity-mask handler)) (handler dy))))))))
  (define (page! tree n direction)
    (scroll-by! tree n (* direction .875 (span (node-bounds n) (horizontal? n)))))
  (define (key-scroll! tree n key)
    (let* ([choices (if (and n (pair? (chain n))) (chain n) (tree-scrolls tree))]
           [viewport (find (lambda (p)
                             (and (available? p) (scrollable? p)
                               (case key
                                 [(left right) (horizontal? p)]
                                 [(up down) (not (horizontal? p))]
                                 [else #t]))) choices)])
      (when viewport
        (case key
          [(home) (scroll-to! tree viewport 0)]
          [(end) (scroll-to! tree viewport (scroll-limit viewport))]
          [(page-up page-down) (page! tree viewport (if (eq? key 'page-up) -1 1))]
          [(left up) (scroll-by! tree viewport -44)]
          [(right down) (scroll-by! tree viewport 44)]))
      #f))
  (define (reveal! tree n)
    ;; Resolve each ancestor by ID again after a virtual window changes.
    (for-each
      (lambda (parent)
        (let ([p (find-id tree (node-id parent))] [item (find-id tree (node-id n))])
          (when (and p item)
            (let* ([x? (horizontal? p)] [outer (node-bounds p)] [inner (node-bounds item)]
                   [d (- (origin inner x?) (origin outer x?))]
                   [end (+ d (- (span inner x?) (span outer x?)))])
              (cond [(< d 0) (scroll-by! tree p d)]
                    [(> end 0) (scroll-by! tree p (min d end))])))))
      (node-parents n)))
  (define (traverse! tree backwards?)
    (let* ([items (filter (lambda (n) (and (control? n) (available? n))) (nodes tree))]
           [items (if backwards? (reverse items) items)]
           [tail (memq (focused tree) items)]
           [next (cond [(and tail (pair? (cdr tail))) (cadr tail)]
                       [(find visible? items) => values]
                       [(pair? items) (car items)] [else #f])])
      (focus! tree next)
      (when next (reveal! tree next))))
  (define (activate n)
    (and (available? n) (memq (node-role n) '(button checkbox switch radio choice))
         (option (node-el n) 'action #f)))
  (define (slider-tick n value)
    (let* ([range (node-range n)] [low (car range)] [high (cadr range)] [step (caddr range)]
           [v (cond [(<= value low) low] [(>= value high) high]
                    [else (min high (+ low (* step (exact (floor (+ 1/2 (/ (- value low) step)))))))])])
      v))
  (define (slider-set n value)
    (let ([v (slider-tick n value)])
      (and (not (= (node-value n) v)) ((option (node-el n) 'action #f) v))))
  (define (slider-pointer n x up? dragged?)
    (let* ([track (slider-track n)] [width (l:width track)] [range (node-range n)]
           [low (car range)] [high (cadr range)])
      (and (positive? width)
           (let* ([p (/ (- x (l:x track)) width)]
                  [value (+ low (* (- high low) (if (eq? (node-direction n) 'rtl) (- 1 p) p)))]
                  [preview (option (node-el n) 'preview #f)])
             ;; Preview may already be reflected in the controlled value.
             ;; The final change must still fire once when the pointer lifts.
             (if (and preview dragged?)
                 ((if up? (option (node-el n) 'action #f) preview) (slider-tick n value))
                 (slider-set n value))))))
  (define (slider-step n key)
    (let* ([range (node-range n)] [low (car range)] [high (cadr range)] [step (caddr range)]
           [v (node-value n)] [dir (if (eq? (node-direction n) 'rtl) -1 1)])
      ;; A partial last step still reaches the endpoint. From there, go
      ;; back to the last tick, even for an inexact step such as 0.1.
      (define (by count)
        (let* ([units (/ (- v low) step)] [nearest (round units)]
               [k (if (< (abs (- units nearest)) 1e-9) nearest
                      ((if (positive? count) floor ceiling) units))])
          (+ low (* step (+ (exact k) count)))))
      (slider-set n
        (case key
          [(home) low] [(end) high]
          [(up page-forward) (by 1)] [(down page-backward) (by -1)]
          [(left) (by (- dir))] [(right) (by dir)]
          [(page-down) (by -10)] [(page-up) (by 10)]
          [else (by (if (= v high) -1 1))]))))
  (define (radio-move tree n key)
    (let* ([group (option (node-el n) 'radio-group #f)]
           [choices (filter (lambda (item)
                              (and (eq? (node-role item) 'radio) (available? item)
                                   (equal? group (option (node-el item) 'radio-group #f))))
                            (nodes tree))]
           [back? (or (eq? key 'up) (eq? key (if (eq? (node-direction n) 'rtl) 'right 'left)))]
           [items (if back? (reverse choices) choices)]
           [tail (memq n items)]
           [next (and tail (if (pair? (cdr tail)) (cadr tail) (car items)))])
      (and next (not (eq? n next))
           (begin (focus! tree next) (reveal! tree next) (activate next)))))
  (define (gesture n event)
    (let ([handler (and n (option (node-el n) 'gestures #f))])
      (and handler (handler event))))

  ;; The host supplies pixel hit testing and visual movement. Headless
  ;; callers can pass logical indices directly with select/place events.
  (define field-hit (make-parameter #f))
  (define field-move (make-parameter (lambda (tree n key) #f)))
  (define (edit! tree n key payload extend?)
    (define ed (tree-editor tree))
    (sync-editor! tree n #f)
    (cond
      [(and (memq key '(enter submit)) (or (eq? key 'submit) (not (node-multiline? n))))
       (and (not (node-error n))
            (begin (focus! tree #f) (option (node-el n) 'submit #f)))]
      [(eq? key 'select) (e:select! ed (car payload) (cadr payload))]
      [else
       (let* ([visual (and (memq key '(left right up down home end))
                           (or extend? (= (e:anchor ed) (e:cursor ed)) (not (memq key '(left right))))
                           ((field-move) tree n key))]
              [next (if visual (e:command! ed 'place visual extend?)
                        (e:command! ed key payload extend?))])
         (and next ((option (node-el n) 'action #f) next)))]))

  (define (drag-viewport! tree p n viewport x y time up?)
    (define x? (horizontal? viewport))
    (define lane (node-lane viewport))
    (define starting? (not (tree-dragging tree)))
    (define prior (if (eqv? (node-id viewport) (car p)) (list-ref p 6) 0))
    (when starting?
      (s:grab! lane (if x? (cadr p) (caddr p)) (list-ref p 4))
      (tree-dragging-set! tree (node-id viewport))
      ;; Transfer capture to the viewport before its original child unmounts.
      (tree-capture-set! tree
        (list (node-id viewport) (cadr p) (caddr p) #t (list-ref p 4) #f prior))
      (focus! tree #f))
    (s:drag! lane (if x? x y) time (reduced-motion? tree))
    (when up?
      (s:release! lane time (reduced-motion? tree)
                  (if (< (- time (list-ref p 4)) .25) prior 0))
      (tree-dragging-set! tree #f)
      (tree-capture-set! tree #f))
    (refresh-scroll! tree)
    (and starting? (not (eq? n viewport)) (gesture n '(cancel))))
  ;; A hit on a selection handle carries the opposite endpoint as
  ;; anchor. Keep it even when the dragged endpoint crosses that anchor.
  (define (begin-selection! tree n x y previous)
    (and (field-hit) (eq? n (focused tree)) (eq? (node-role n) 'field)
         (begin
           ;; An unfocused field shows its first line, even when the
           ;; initial keyboard caret would be at the end of the document.
           (unless (eq? n previous) (e:select! (tree-editor tree) 0 0))
           (let ([pos ((field-hit) tree n x y #t)])
             (when (integer? pos) (e:select! (tree-editor tree) pos pos))
             pos))))
  (define (select-word! ed pos)
    (define s (e:value ed))
    (define n (string-length s))
    (define (space? j) (char-whitespace? (string-ref s j)))
    (let* ([i (if (and (positive? pos) (or (= pos n) (space? pos))) (- pos 1) pos)]
           [a (let loop ([i i])
                (if (or (zero? i) (space? (- i 1))) i (loop (- i 1))))]
           [b (let loop ([i i]) (if (or (= i n) (space? i)) i (loop (+ i 1))))])
      (e:select! ed a b)))
  (define (pointer! tree kind x y time)
    (define hit (target tree x y))
    (define p (tree-capture tree))
    (define thumb (tree-thumb tree))
    (define edge (and (eq? kind 'down) (not p) (not thumb) (tree-pointer tree) (edge-at hit x y)))
    (cond
      [edge (grab-thumb! tree edge x y) #f]
      [thumb
       (when (memq kind '(move up))
         (move-thumb! tree (find-id tree (car thumb)) x y)
         (when (eq? kind 'up)
           (tree-thumb-set! tree #f)
           (tree-pointer-set! tree (list x y))
           (refresh-hover! tree)))
       #f]
      [else (case kind
      [(down)
       (unless p
         (let* ([previous (focused tree)]
                [coasting (find (lambda (n) (s:moving? (node-lane n))) (chain hit))]
                [prior (if coasting (s:momentum (node-lane coasting)) 0)])
           (when coasting
             (s:settle! (node-lane coasting))
             (refresh-scroll! tree))
           ;; A pointer action inside an active editor keeps its IME session.
           (unless (and previous hit (not coasting) (eq? 'field (node-role previous))
                        (let inside? ([n previous])
                          (or (eq? n hit) (exists inside? (node-children n)))))
             (focus! tree (and (not coasting) hit (control? hit) hit)))
           (when hit (tree-capture-set! tree
                       (list (node-id (or coasting hit)) x y #f time
                             (and (not coasting) (begin-selection! tree hit x y previous))
                             prior)))))
       #f]
      [(move up)
       (and p
         (let* ([n (find-id tree (car p))]
                [dx (- x (cadr p))] [dy (- y (caddr p))]
                [drag? (or (cadddr p) (> (+ (* dx dx) (* dy dy)) 64))]
                [held? (>= (- time (list-ref p 4)) .5)]
                [x? (> (abs dx) (abs dy))]
                [selection-start (and (pair? (list-tail p 5)) (list-ref p 5))]
                [viewport (or (find-id tree (tree-dragging tree))
                              (and drag? (not (cadddr p)) (not (pair? selection-start))
                                   (not (and selection-start (or x? held?)))
                                   (not (and n x? (eq? (node-role n) 'slider)))
                                   (pick-axis (chain n) x? (- (if x? dx dy)))))])
           (cond
             [viewport (drag-viewport! tree p n viewport x y time (eq? kind 'up))]
             [(and (available? n) (eq? (node-role n) 'slider))
              (cond [(eq? kind 'up) (tree-capture-set! tree #f)]
                    [(and drag? (not (cadddr p)))
                     (tree-capture-set! tree (list (car p) (cadr p) (caddr p) #t (list-ref p 4)))])
              (and (or (eq? kind 'up) drag?) (slider-pointer n x (eq? kind 'up) drag?))]
             [(and selection-start (eq? n (focused tree)) (or drag? held?))
              (tree-capture-set! tree
                (and (eq? kind 'move) (list (car p) (cadr p) (caddr p) drag? (list-ref p 4) selection-start)))
              (let* ([ed (tree-editor tree)] [pos (and (field-hit) ((field-hit) tree n x y #f))]
                     [anchor (if (pair? selection-start) (cdr selection-start) selection-start)]
                     [len (string-length (e:value ed))])
                (cond [drag? (when pos (e:select! ed (min len anchor) (if (pair? pos) (car pos) pos)))]
                      [(and (eq? kind 'up) (integer? selection-start)) (select-word! ed (min len anchor))]))
              #f]
             [(eq? kind 'move)
              (and drag?
                   (begin
                     (tree-capture-set! tree (list (car p) (cadr p) (caddr p) #t (list-ref p 4)))
                     (gesture n (list 'drag x y dx dy))))]
             [else
              (tree-capture-set! tree #f)
              (cond [drag? (gesture n (list 'drag-end x y dx dy))]
                    [(not (eq? n hit)) #f]
                    [(and held? (option (node-el n) 'gestures #f))
                     (gesture n (list 'long-press x y))]
                    [else (or (activate n) (gesture n (list 'tap x y)))])])))]
      [else #f])]))

  ;; Consume normalized input. Return a single application message or #f.
  ;; The host compares interaction state to decide whether to repaint.
  (define (input! tree event)
    (define kind (car event))
    (define n (focused tree))
    (define p (tree-capture tree))
    (case kind
      [(touch-down)
       (tree-pointer-set! tree #f)
       (refresh-hover! tree)
       (tree-keyboard?-set! tree #f)]
      [(down blur) (tree-keyboard?-set! tree #f)]
      [(key focus) (tree-keyboard?-set! tree #t)])
    (case kind
      [(touch-down) (apply pointer! tree 'down (cdr event))]
      [(down move up) (apply pointer! tree kind (cdr event))]
      [(hover)
       (tree-pointer-set! tree (cdr event))
       (refresh-hover! tree) #f]
      [(wheel)
       (let ([args (cddr event)])
         (wheel! tree (cadr event) (if (null? args) 0 (car args))
                 (if (and (pair? args) (pair? (cdr args))) (cdr args) (tree-pointer tree))))]
      [(cancel blur)
       (tree-thumb-set! tree #f)
       (tree-edge-set! tree #f)
       (tree-pointer-set! tree #f)
       (for-each (lambda (n) (s:settle! (node-lane n))) (tree-scrolls tree))
       (tree-dragging-set! tree #f)
       (when (pair? (tree-scrolls tree)) (refresh-scroll! tree))
       (tree-capture-set! tree #f)
       (tree-hover-set! tree #f)
       (e:command! (tree-editor tree) 'compose "" #f)
       (and p
            (let* ([item (find-id tree (car p))]
                   [preview (and item (cadddr p) (option (node-el item) 'preview #f))])
              (if preview (preview #f) (gesture item '(cancel)))))]
      [(activate focus page-forward page-backward set-progress)
       (let ([item (find-id tree (cadr event))])
         (and (available? item) (visible? item)
           (cond
             [(and (eq? (node-role item) 'slider) (not (eq? kind 'focus)))
              (focus! tree item)
              (if (eq? kind 'set-progress)
                  (and (finite-real? (caddr event)) (slider-set item (caddr event)))
                  (slider-step item kind))]
             [(eq? kind 'set-progress) #f]
             [(scrollable? item)
              (case kind
                [(page-forward) (page! tree item 1)]
                [(page-backward) (page! tree item -1)]
                [(activate) (page! tree item (if (can-scroll? item 1) 1 -1))]
                [else (focus! tree item)])
              #f]
             [(and (control? item) (memq kind '(activate focus)))
              (focus! tree item)
              (and (eq? kind 'activate) (activate item))]
             [else #f])))]
      [(key)
       (case (cadr event)
         [(tab backtab) (traverse! tree (eq? 'backtab (cadr event))) #f]
         [(escape) (focus! tree #f) (back-message tree)]
         [else
          (cond [(and (available? n) (eq? (node-role n) 'slider)
                      (memq (cadr event) '(left right up down page-up page-down home end enter space)))
                 (slider-step n (cadr event))]
                [(and (available? n) (eq? (node-role n) 'radio)
                      (option (node-el n) 'radio-group #f)
                      (memq (cadr event) '(left right up down)))
                 (radio-move tree n (cadr event))]
                [(and (memq (cadr event) '(left right up down page-up page-down home end))
                      (or (not n) (not (eq? (node-role n) 'field))
                          (memq (cadr event) '(page-up page-down))))
                 (key-scroll! tree n (cadr event))]
                [(not n) #f]
                [(eq? (node-role n) 'field) (edit! tree n (cadr event) #f (memq 'shift (cddr event)))]
                [(memq (cadr event) '(enter space)) (activate n)]
                [else #f])])]
      [(compose text paste select place)
       (and n (eq? (node-role n) 'field)
            (edit! tree n kind (if (eq? kind 'select) (cdr event) (cadr event))
                   (memq 'shift (cddr event))))]
      [else (error 'input! "unknown UI event" event)]))

  (bind-tree! with
              (lambda (n key)
                (if (eq? key 'origin)
                    (map cdr (filter (lambda (p) (eq? (car p) key)) (element-options (node-el n))))
                    (option (node-el n) key #f)))
              (lambda (el) (and (element? el) (option el 'origin #f)))
              (lambda (n) (constraint (node-el n) (node-theme n)))))
