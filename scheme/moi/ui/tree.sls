(library (moi ui tree)
  (export (rename (with-modifiers with)) for define-component
          row column stack inset size label button checkbox field canvas spacer
          themed type-style surface node-theme node-type node-finish
          disabled inert selected paint gestures focus-visible?
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter node-children
          transition offset animate animated advance! animating? reduced-motion? set-reduced-motion!
          autofocus on-submit on-back on-wheel back-message input!)
  (import (chezscheme) (prefix (moi layout) l:) (prefix (moi motion) m:)
          (prefix (moi theme) t:))

  ;; Elements are values. Modifiers return a new description so a shared
  ;; subtree can be used in several places without sharing interaction state.
  (define-record-type element (fields key kind options children))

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
                 #'(define name
                     (rec invoke
                       (case-lambda
                         clause ...
                         [(param ...)
                          (let ([result (let () body more ...)])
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
  (define (disabled flag el) (with el 'disabled flag))
  (define (inert flag el) (with el 'inert (and flag #t)))
  (define (selected flag el) (with el 'selected flag))
  (define (paint painter el) (with el 'paint painter))
  (define (gestures handler el) (with el 'gestures handler))
  (define (autofocus el) (with el 'autofocus #t))
  (define (on-submit message el) (with el 'submit message))
  (define (on-back message el) (with el 'back message))
  (define (on-wheel proc el) (with el 'wheel proc))
  (define (root-option tree key)
    (and (tree-root tree) (option (node-el (tree-root tree)) key #f)))
  (define (back-message tree) (root-option tree 'back))
  (define (themed theme el)
    (unless (t:theme? theme) (error 'themed "expected a theme" theme))
    (with el 'theme theme))
  (define (type-style name el)
    (t:type-size t:night name)
    (with el 'type name))
  (define (surface key finish padding child)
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
  (define (offset dx dy el) (with el 'offset (cons dx dy)))
  (define (animate name goal curve el)
    (check-curve 'animate curve)
    (unless (symbol? name) (error 'animate "expected a channel name" name))
    (let ([channels (option el 'channels '())])
      (when (assq name channels) (error 'animate "duplicate channel" name))
      (with el 'channels (cons (list name goal curve) channels))))
  (define (group key role args children)
    (make-element key role (list (cons 'args args)) children))
  (define (row key gap align . children) (group key 'row (list gap align) children))
  (define (column key gap align . children) (group key 'column (list gap align) children))
  (define (stack key horizontal vertical . children)
    (group key 'stack (list horizontal vertical) children))
  (define (inset key padding child) (group key 'inset (list padding) (list child)))
  (define (leaf key role name value action)
    (unless (and (string? name) (or (memq role '(canvas spacer)) (> (string-length name) 0)))
      (error role "expected a nonempty accessible name" name))
    (make-element key role
      (list (cons 'name name) (cons 'value value) (cons 'action action)) '()))
  (define (label key name) (leaf key 'label name #f #f))
  (define (button key name message) (leaf key 'button name #f message))
  (define (checkbox key name checked? message)
    (unless (boolean? checked?) (error 'checkbox "expected a boolean" checked?))
    (leaf key 'checkbox name checked? message))
  (define (field key name text on-change)
    (unless (and (string? text) (procedure? on-change))
      (error 'field "expected text and a message constructor"))
    (leaf key 'field name text on-change))
  (define (canvas key painter) (paint painter (leaf key 'canvas "" #f #f)))
  (define (spacer key) (leaf key 'spacer "" #f #f))

  (define-record-type node
    (fields id el destination enabled? inert? children curve theme
            (mutable bounds) (mutable geometry) (mutable channels)))
  (define (animated n name)
    (let ([entry (assq name (node-channels n))])
      (unless entry (error 'animated "unknown channel" name))
      (m:value (cdr entry))))
  (define (element-type el)
    (option el 'type (if (eq? (element-kind el) 'label) 'body 'control)))
  (define (node-type n) (element-type (node-el n)))
  (define (node-finish n) (option (node-el n) 'finish #f))
  (define (node-key n) (element-key (node-el n)))
  (define (node-role n) (element-kind (node-el n)))
  (define (node-name n) (option (node-el n) 'name ""))
  (define (node-value n) (option (node-el n) 'value #f))
  (define (node-selected? n) (option (node-el n) 'selected #f))
  (define (node-painter n) (option (node-el n) 'paint #f))
  (define (control? n) (memq (node-role n) '(button checkbox field)))
  (define (available? n)
    (and n (node-enabled? n) (not (node-inert? n)) (positive? (l:width (node-bounds n)))
         (positive? (l:height (node-bounds n)))))
  (define-record-type (tree new-tree tree?)
    (fields (mutable root) (mutable flat) (mutable serial)
            (mutable focus) (mutable hover) (mutable capture)
            (mutable cursor) (mutable composition) (mutable pointer)
            (mutable moving) (mutable reduced?) (mutable keyboard?)))
  (define (make-tree) (new-tree #f '() 0 #f #f #f 0 "" #f '() #f #f))
  (define (focus-visible? tree) (and (tree-focus tree) (tree-keyboard? tree)))
  (define nodes tree-flat)
  (define cursor tree-cursor)
  (define composition tree-composition)
  (define (semantics tree)
    (filter (lambda (n) (and (not (node-inert? n))
                             (or (control? n) (eq? (node-role n) 'label)))) (nodes tree)))
  (define (find-id tree id)
    (and id (find (lambda (n) (= (node-id n) id)) (nodes tree))))
  (define (focused tree) (find-id tree (tree-focus tree)))
  (define (hovered tree) (find-id tree (tree-hover tree)))
  (define (pressed tree)
    (let ([p (tree-capture tree)])
      (and p (not (cadddr p)) (find-id tree (car p)))))
  (define (focus! tree n)
    (unless (eq? (focused tree) n)
      (tree-focus-set! tree (and n (node-id n)))
      (tree-composition-set! tree "")
      (tree-cursor-set! tree
        (if (and n (eq? 'field (node-role n))) (string-length (node-value n)) 0))))

  (define (spacing theme n) (if (symbol? n) (t:space theme n) n))
  (define (default-height el theme)
    (define (line-height) (ceiling (* 1.5 (t:type-size theme (element-type el)))))
    (case (element-kind el)
      [(label) (max 32 (line-height))]
      [(button checkbox field)
       (max (t:space theme (if (eq? (element-kind el) 'field) 'field 'control))
            (+ (line-height) (* 2 (t:space theme 'ring))))]
      [else #f]))
  (define (constraint el inherited)
    (let ([theme (option el 'theme inherited)] [height (assq 'height (element-options el))])
      (l:item (element-key el) (option el 'width #f)
              (if height (cdr height) (default-height el theme)))))
  (define (arrange el bounds theme)
    (let ([args (option el 'args '())]
          [items (map (lambda (child) (constraint child theme)) (element-children el))])
      (case (element-kind el)
        [(inset surface)
         (apply l:stack (l:inset bounds (spacing theme (car args))) 'center 'center items)]
        [(row column)
         (apply (if (eq? (element-kind el) 'row) l:row l:column)
                bounds (spacing theme (car args)) (cadr args) items)]
        [(stack) (apply l:stack bounds (car args) (cadr args) items)]
        [else #f])))

  ;; The layout pass always computes destinations. Only the presentation
  ;; bounds are sampled per frame, shared by painting, semantics and input.
  (define (shift box delta)
    (if delta (l:bounds (+ (l:x box) (car delta)) (+ (l:y box) (cdr delta))
                        (l:width box) (l:height box))
        box))
  (define (components b) (list (l:x b) (l:y b) (l:width b) (l:height b)))
  (define (geometry same box curve)
    (and same curve
         (let* ([tracks (or (node-geometry same) (map m:at (components (node-bounds same))))]
                [next (map (lambda (t goal) (m:retarget t goal curve)) tracks (components box))])
           (and (exists m:moving? next) next))))
  (define (channels same el reduced? theme)
    (map (lambda (spec)
           (let* ([name (car spec)] [goal (cadr spec)]
                  [prior (and same (assq name (node-channels same)))])
             (cons name (if (and prior (not reduced?))
                            (m:retarget (cdr prior) goal (resolve-curve theme (caddr spec)))
                            (m:at goal)))))
         (option el 'channels '())))
  (define (in-flight? n)
    (or (node-geometry n) (exists (lambda (entry) (m:moving? (cdr entry))) (node-channels n))))
  (define reduced-motion? tree-reduced?)
  (define (animating? tree) (pair? (tree-moving tree)))
  (define (sample! tree step)
    (define (sample-node! n)
      (when (node-geometry n)
        (let* ([next (map step (node-geometry n))]
               [moving (and (exists m:moving? next) next)])
          (node-geometry-set! n moving)
          (node-bounds-set! n
            (if moving
                (l:bounds (m:value (car next)) (m:value (cadr next))
                          (max 0 (m:value (caddr next))) (max 0 (m:value (cadddr next))))
                (node-destination n)))))
      (node-channels-set! n
        (map (lambda (entry) (cons (car entry) (step (cdr entry)))) (node-channels n))))
    (for-each sample-node! (tree-moving tree))
    (tree-moving-set! tree (filter in-flight? (tree-moving tree)))
    (refresh-hover! tree)
    (animating? tree))
  (define (advance! tree dt)
    (unless (and (real? dt) (finite? dt) (>= dt 0))
      (error 'advance! "expected a nonnegative finite interval" dt))
    (if (and (animating? tree) (> dt 0))
        (sample! tree (lambda (t) (m:advance t dt)))
        (animating? tree)))
  (define (set-reduced-motion! tree flag)
    (unless (boolean? flag) (error 'set-reduced-motion! "expected a boolean" flag))
    (tree-reduced?-set! tree flag)
    (when (and flag (animating? tree)) (sample! tree m:finish)))

  ;; Match only children under the same surviving parent. Every incarnation
  ;; has a unique ID, including a key removed and later reinserted.
  (define (same-box? a b)
    (and (= (l:x a) (l:x b)) (= (l:y a) (l:y b))
         (= (l:width a) (l:width b)) (= (l:height a) (l:height b))))
  (define (reconcile! tree el area)
    (define last-id (tree-serial tree))
    (define serial last-id)
    (define (build el box old enabled? inert? inherited parent-theme)
      (let* ([same (and old (equal? (node-key old) (element-key el))
                         (eq? (node-role old) (element-kind el)) old)]
             [theme (option el 'theme parent-theme)]
             [curve (option el 'transition inherited)]
             [box (shift box (option el 'offset #f))]
             [enabled? (and enabled? (not (option el 'disabled #f)))]
             [inert? (or inert? (option el 'inert #f))])
        (if (and same (eq? el (node-el same)) (eq? enabled? (node-enabled? same))
                 (eq? inert? (node-inert? same))
                 (eq? theme (node-theme same)) (eq? curve (node-curve same))
                 (same-box? (node-destination same) box))
            same
            (let ([layout (arrange el box theme)] [previous (make-hashtable equal-hash equal?)])
              (when same
                (for-each (lambda (n) (hashtable-set! previous (node-key n) n))
                          (node-children same)))
              (let ([id (if same (node-id same)
                            (begin (set! serial (+ 1 serial)) serial))]
                    [tracks (geometry same box (and (not (reduced-motion? tree))
                                                     (resolve-curve theme curve)))])
                (make-node id el box enabled? inert?
                  (map (lambda (child)
                         (let ([key (element-key child)])
                           (build child (l:bounds-of layout key)
                                  (hashtable-ref previous key #f) enabled? inert? curve theme)))
                       (element-children el))
                  curve theme (if tracks (node-bounds same) box) tracks
                  (channels same el (reduced-motion? tree) theme)))))))
    (define (flatten n rest) (cons n (fold-right flatten rest (node-children n))))
    (constraint el t:night)
    (let ([root (build el area (tree-root tree) #t #f #f t:night)])
      (tree-root-set! tree root)
      (tree-flat-set! tree (flatten root '()))
      (tree-moving-set! tree (filter in-flight? (nodes tree)))
      (tree-serial-set! tree serial)
      (when (> serial last-id)
        (let ([first (find (lambda (n)
                             (and (> (node-id n) last-id) (control? n) (available? n)
                                  (option (node-el n) 'autofocus #f)))
                           (nodes tree))])
          (when first (focus! tree first)))))
    (let ([n (focused tree)] [p (tree-capture tree)])
      (unless (available? n)
        (tree-focus-set! tree #f)
        (tree-composition-set! tree "")
        (tree-cursor-set! tree 0))
      (when (and (available? n) (eq? (node-role n) 'field))
        (tree-cursor-set! tree (min (cursor tree) (string-length (node-value n)))))
      (when (and p (not (available? (find-id tree (car p)))))
        (tree-capture-set! tree #f))
      (refresh-hover! tree))
    tree)

  (define (target tree x y)
    ;; A disabled control still blocks hits on controls underneath it.
    (fold-left
      (lambda (hit n)
        (if (and (or (control? n) (option (node-el n) 'gestures #f))
                 (l:contains? (node-bounds n) x y))
            (and (available? n) n)
            hit))
      #f (nodes tree)))

  (define (refresh-hover! tree)
    (let ([point (tree-pointer tree)])
      (when point
        (let ([hit (apply target tree point)])
          (tree-hover-set! tree (and hit (node-id hit)))))))

  (define (traverse! tree backwards?)
    (let* ([items (filter (lambda (n) (and (control? n) (available? n))) (nodes tree))]
           [items (if backwards? (reverse items) items)]
           [tail (memq (focused tree) items)])
      (focus! tree (cond [(and tail (pair? (cdr tail))) (cadr tail)]
                         [(pair? items) (car items)] [else #f]))))
  (define (activate n)
    (and (available? n) (memq (node-role n) '(button checkbox))
         (option (node-el n) 'action #f)))
  (define (gesture n event)
    (let ([handler (and n (option (node-el n) 'gestures #f))])
      (and handler (handler event))))

  (define (edit! tree n kind value)
    (define text (node-value n))
    (define end (string-length text))
    (define pos (cursor tree))
    (define (move! at) (tree-cursor-set! tree at) #f)
    (define (replace! start stop insert)
      (let ([next (string-append (substring text 0 start) insert (substring text stop end))])
        (and (not (string=? next text))
             (begin
               (move! (+ start (string-length insert)))
               ((option (node-el n) 'action #f) next)))))
    (case kind
      [(compose) (tree-composition-set! tree value) #f]
      [(text)
       (tree-composition-set! tree "")
       (replace! pos pos
         (list->string (filter (lambda (ch) (char>=? ch #\space)) (string->list value))))]
      [(key)
       (case value
         [(enter) (focus! tree #f) (option (node-el n) 'submit #f)]
         [(left) (move! (max 0 (- pos 1)))]
         [(right) (move! (min end (+ pos 1)))]
         [(home) (move! 0)]
         [(end) (move! end)]
         [(backspace) (and (> pos 0) (replace! (- pos 1) pos ""))]
         [(delete) (and (< pos end) (replace! pos (+ pos 1) ""))]
         [else #f])]
      [else #f]))

  (define (pointer! tree kind x y time)
    (define hit (target tree x y))
    (define p (tree-capture tree))
    (case kind
      [(down)
       (unless p
         (focus! tree (and hit (control? hit) hit))
         (when hit (tree-capture-set! tree (list (node-id hit) x y #f time))))
       #f]
      [(move up)
       (and p
         (let* ([n (find-id tree (car p))]
                [dx (- x (cadr p))] [dy (- y (caddr p))]
                [drag? (or (cadddr p) (> (+ (* dx dx) (* dy dy)) 64))]
                [held? (>= (- time (list-ref p 4)) .5)])
           (cond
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
      [else #f]))

  ;; Consume normalized input. Return a single application message or #f.
  ;; The host compares interaction state to decide whether to repaint.
  (define (input! tree event)
    (define kind (car event))
    (define n (focused tree))
    (define p (tree-capture tree))
    (case kind
      [(down blur) (tree-keyboard?-set! tree #f)]
      [(key focus) (tree-keyboard?-set! tree #t)])
    (case kind
      [(down move up) (apply pointer! tree kind (cdr event))]
      [(hover)
       (tree-pointer-set! tree (cdr event))
       (refresh-hover! tree) #f]
      [(wheel)
       (let ([handler (root-option tree 'wheel)]) (and handler (handler (cadr event))))]
      [(cancel blur)
       (tree-pointer-set! tree #f)
       (tree-capture-set! tree #f)
       (tree-hover-set! tree #f)
       (tree-composition-set! tree "")
       (and p (gesture (find-id tree (car p)) '(cancel)))]
      [(activate focus)
       (let ([item (find-id tree (cadr event))])
         (and (available? item) (control? item)
              (begin (focus! tree item)
                     (and (eq? kind 'activate) (activate item)))))]
      [(key)
       (case (cadr event)
         [(tab backtab) (traverse! tree (eq? 'backtab (cadr event))) #f]
         [(escape) (focus! tree #f) (back-message tree)]
         [else
          (cond [(not n) #f]
                [(eq? (node-role n) 'field) (edit! tree n kind (cadr event))]
                [(memq (cadr event) '(enter space)) (activate n)]
                [else #f])])]
      [(compose text)
       (and n (eq? (node-role n) 'field) (edit! tree n kind (cadr event)))]
      [else (error 'input! "unknown UI event" event)])))
