(library (moi ui tree)
  (export row column stack inset size label button checkbox field canvas spacer
          disabled selected paint gestures
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter
          input!)
  (import (chezscheme) (prefix (moi layout) l:))

  ;; Elements are values. Modifiers return a new description so a shared
  ;; subtree can be used in several places without sharing interaction state.
  (define-record-type element (fields key kind options children))
  (define (option el key default)
    (let ([entry (assq key (element-options el))]) (if entry (cdr entry) default)))
  (define (with el key value)
    (make-element (element-key el) (element-kind el)
      (cons (cons key value) (element-options el)) (element-children el)))
  (define (size w h el) (with (with el 'width w) 'height h))
  (define (disabled flag el) (with el 'disabled flag))
  (define (selected flag el) (with el 'selected flag))
  (define (paint painter el) (with el 'paint painter))
  (define (gestures handler el) (with el 'gestures handler))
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
  (define (label key name) (size #f 32 (leaf key 'label name #f #f)))
  (define (button key name message) (size #f 52 (leaf key 'button name #f message)))
  (define (checkbox key name checked? message)
    (unless (boolean? checked?) (error 'checkbox "expected a boolean" checked?))
    (size #f 52 (leaf key 'checkbox name checked? message)))
  (define (field key name text on-change)
    (unless (and (string? text) (procedure? on-change))
      (error 'field "expected text and a message constructor"))
    (size #f 56 (leaf key 'field name text on-change)))
  (define (canvas key painter) (paint painter (leaf key 'canvas "" #f #f)))
  (define (spacer key) (leaf key 'spacer "" #f #f))

  (define-record-type node (fields id el bounds enabled? children))
  (define (node-key n) (element-key (node-el n)))
  (define (node-role n) (element-kind (node-el n)))
  (define (node-name n) (option (node-el n) 'name ""))
  (define (node-value n) (option (node-el n) 'value #f))
  (define (node-selected? n) (option (node-el n) 'selected #f))
  (define (node-painter n) (option (node-el n) 'paint #f))
  (define (control? n) (memq (node-role n) '(button checkbox field)))
  (define (available? n)
    (and n (node-enabled? n) (positive? (l:width (node-bounds n)))
         (positive? (l:height (node-bounds n)))))
  (define-record-type (tree new-tree tree?)
    (fields (mutable root) (mutable flat) (mutable serial)
            (mutable focus) (mutable hover) (mutable capture)
            (mutable cursor) (mutable composition)))
  (define (make-tree) (new-tree #f '() 0 #f #f #f 0 ""))
  (define nodes tree-flat)
  (define cursor tree-cursor)
  (define composition tree-composition)
  (define (semantics tree)
    (filter (lambda (n) (or (control? n) (eq? (node-role n) 'label))) (nodes tree)))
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

  (define (constraint el)
    (l:item (element-key el) (option el 'width #f) (option el 'height #f)))
  (define (arrange el bounds)
    (let ([args (option el 'args '())] [items (map constraint (element-children el))])
      (case (element-kind el)
        [(inset) (apply l:stack (l:inset bounds (car args)) 'center 'center items)]
        [(row column stack)
         (apply (case (element-kind el) [(row) l:row] [(column) l:column] [else l:stack])
                bounds (car args) (cadr args) items)]
        [else #f])))

  ;; Match only children under the same surviving parent. Every incarnation
  ;; has a unique ID, including a key removed and later reinserted.
  (define (same-box? a b)
    (and (= (l:x a) (l:x b)) (= (l:y a) (l:y b))
         (= (l:width a) (l:width b)) (= (l:height a) (l:height b))))
  (define (reconcile! tree el area)
    (define serial (tree-serial tree))
    (define (build el box old enabled?)
      (let* ([same (and old (equal? (node-key old) (element-key el))
                         (eq? (node-role old) (element-kind el)) old)]
             [enabled? (and enabled? (not (option el 'disabled #f)))])
        (if (and same (eq? el (node-el same)) (eq? enabled? (node-enabled? same))
                 (same-box? (node-bounds same) box))
            same
            (let ([layout (arrange el box)] [previous (make-hashtable equal-hash equal?)])
              (when same
                (for-each (lambda (n) (hashtable-set! previous (node-key n) n))
                          (node-children same)))
              (let ([id (if same (node-id same)
                            (begin (set! serial (+ 1 serial)) serial))])
                (make-node id el box enabled?
                  (map (lambda (child)
                         (let ([key (element-key child)])
                           (build child (l:bounds-of layout key)
                                  (hashtable-ref previous key #f) enabled?)))
                       (element-children el))))))))
    (define (flatten n rest) (cons n (fold-right flatten rest (node-children n))))
    (constraint el)
    (let ([root (build el area (tree-root tree) #t)])
      (tree-root-set! tree root)
      (tree-flat-set! tree (flatten root '()))
      (tree-serial-set! tree serial))
    (let ([n (focused tree)] [p (tree-capture tree)])
      (unless (available? n)
        (tree-focus-set! tree #f)
        (tree-composition-set! tree "")
        (tree-cursor-set! tree 0))
      (when (and (available? n) (eq? (node-role n) 'field))
        (tree-cursor-set! tree (min (cursor tree) (string-length (node-value n)))))
      (when (and p (not (available? (find-id tree (car p)))))
        (tree-capture-set! tree #f))
      (unless (available? (hovered tree)) (tree-hover-set! tree #f)))
    tree)

  (define (target tree x y)
    ;; A disabled control still blocks hits on controls underneath it.
    (fold-left
      (lambda (hit n)
        (if (and (or (control? n) (option (node-el n) 'gestures #f))
                 (l:contains? (node-bounds n) x y))
            (and (node-enabled? n) n)
            hit))
      #f (nodes tree)))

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
         [(enter) (focus! tree #f) #f]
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
      [(down move up) (apply pointer! tree kind (cdr event))]
      [(hover)
       (let ([hit (apply target tree (cdr event))])
         (tree-hover-set! tree (and hit (node-id hit))) #f)]
      [(cancel blur)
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
         [(escape) (focus! tree #f) #f]
         [else
          (cond [(not n) #f]
                [(eq? (node-role n) 'field) (edit! tree n kind (cadr event))]
                [(memq (cadr event) '(enter space)) (activate n)]
                [else #f])])]
      [(compose text)
       (and n (eq? (node-role n) 'field) (edit! tree n kind (cadr event)))]
      [else (error 'input! "unknown UI event" event)])))
