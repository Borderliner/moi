(library (moi ui)
  (export run row column stack inset size label button checkbox field canvas spacer
          disabled selected paint gestures default-paint
          transition offset animate animated advance! animating? reduced-motion? set-reduced-motion!
          reduce-motion?
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor input!
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter)
  (import (chezscheme) (moi ui tree) (only (moi private loop) run-ui)
          (only (moi private native) clear pointer-x pointer-y)
          (prefix (moi layout) l:) (prefix (moi canvas) c:))

  (define frame-interval (foreign-procedure "moi_ui_interval" () double))
  (define system-reduced (foreign-procedure "moi_ui_reduced" () int))
  (define reduce-motion? (make-parameter #f
    (lambda (flag)
      (unless (boolean? flag) (error 'reduce-motion? "expected a boolean" flag))
      flag)))
  (define enable! (foreign-procedure "moi_ui_enable" () void))
  (define kind (foreign-procedure "moi_ui_kind" () string))
  (define input-text (foreign-procedure "moi_ui_text" () string))
  (define px (foreign-procedure "moi_ui_x" () double))
  (define py (foreign-procedure "moi_ui_y" () double))
  (define keyboard (foreign-procedure "moi_ui_keyboard" (double double double double double) void))
  (define target-id (foreign-procedure "moi_ui_target" () int))
  (define item! (foreign-procedure "moi_ui_item"
                  (int int int string string double double double double) void))
  (define publish! (foreign-procedure "moi_ui_publish" () void))
  (define (snapshot tree)
    (map (lambda (n)
           (let ([b (node-bounds n)] [value (node-value n)])
             (list (node-id n)
                   (case (node-role n) [(label) 0] [(button) 1] [(checkbox) 2] [(field) 3])
                   (+ (if (node-enabled? n) 1 0) (if (eq? n (focused tree)) 2 0)
                      (if (node-selected? n) 4 0) (if (eq? value #t) 8 0))
                   (node-name n) (if (string? value) value "")
                   (inexact (l:x b)) (inexact (l:y b))
                   (inexact (l:width b)) (inexact (l:height b)))))
         (filter (lambda (n) (let ([b (node-bounds n)])
                               (and (positive? (l:width b)) (positive? (l:height b)))))
                 (semantics tree))))
  (define (read-event now)
    (let ([tag (string->symbol (kind))])
      (case tag
        [(down move up) (list tag (px) (py) now)]
        [(focus activate) (list tag (target-id))]
        [(hover) (list tag (px) (py))]
        [(text compose) (list tag (input-text))]
        [(cancel blur) (list tag)]
        [else (list 'key tag)])))

  (define (line box left size color text)
    (let ([metrics (c:measure-text size text)])
      (c:label (or left (+ (l:x box) (/ (- (l:width box) (l:width metrics)) 2)))
               (+ (l:y box) (/ (- (l:height box) (l:height metrics)) 2))
               size color text)))

  (define (field-layout tree n)
    (let* ([text (node-value n)] [b (l:inset (node-bounds n) 12 2 12 2)]
           [editing? (eq? n (focused tree))]
           [pos (if editing? (cursor tree) 0)]
           [before (string-append (substring text 0 pos) (if editing? (composition tree) ""))]
           [caret (if (string=? before "") 0 (l:width (c:measure-text 17 before)))]
           [scroll (max 0 (- (+ caret 3) (l:width b)))])
      (values b (- (l:x b) scroll) (- caret scroll)
              (string-append before (substring text pos (string-length text))))))

  (define (sync-keyboard tree)
    (let ([n (focused tree)])
      (if (and n (eq? 'field (node-role n)))
          (let-values ([(b left caret text) (field-layout tree n)])
            (keyboard (inexact (l:x b)) (inexact (l:y b))
                      (inexact (l:width b)) (inexact (l:height b)) (inexact caret)))
          (keyboard 0.0 0.0 0.0 0.0 0.0))))

  (define mint #x9bf1c9)
  (define ink #x111b25)
  (define frost #xeff8f6)
  (define (paint-field tree n)
    (let-values ([(b left offset text) (field-layout tree n)])
      (c:clip b (lambda ()
        (if (string=? text "")
            (line b left 17 #xa5bbca (node-name n))
            (line b left 17 frost text))
        (when (eq? n (focused tree))
          (c:rectangle (l:bounds (+ (l:x b) offset)
                         (+ (l:y b) (/ (l:height b) 2) -11) 2 22) mint))))))

  (define (default-paint tree n)
    (let* ([b (node-bounds n)] [name (node-name n)] [role (node-role n)]
           [focus? (eq? (focused tree) n)] [active? (eq? (pressed tree) n)]
           [over? (eq? (hovered tree) n)]
           [fill (cond [active? #x34546a] [over? #x2a4154] [else #x1e2e3c])])
      (case role
        [(label) (line b #f 18 frost name)]
        [(button checkbox field)
         (when focus? (c:rounded-rect b 16 #xffbf72))
         (c:rounded-rect (l:inset b 3) 13
           (if (and (eq? role 'button) (node-selected? n))
               (cond [active? #x71ccab] [over? #xb4ffdc] [else mint]) fill))
         (case role
           [(button) (line b #f 17 (if (node-selected? n) ink frost) name)]
           [(checkbox)
            (let* ([x (+ (l:x b) 16)] [y (+ (l:y b) (/ (l:height b) 2) -10)]
                   [mark (l:bounds x y 20 20)])
              (c:rounded-rect mark 6 (if (node-value n) mint #xa5bbca))
              (if (node-value n) (line mark #f 14 ink "✓")
                  (c:rounded-rect (l:inset mark 2) 4 ink))
              (line b (+ x 30) 17 frost name))]
           [(field) (paint-field tree n)])])))

  (define (draw tree)
    (clear ink)
    (for-each
      (lambda (n)
        (let ([box (node-bounds n)])
          (when (and (positive? (l:width box)) (positive? (l:height box))
                     (or (node-painter n) (memq (node-role n) '(label button field checkbox))))
            (c:clip box (lambda ()
              (c:opacity (if (node-enabled? n) 1 .5)
                (lambda () ((or (node-painter n) default-paint) tree n))))))))
      (nodes tree)))

  (define (start initial update view on-error)
    (define tree (make-tree))
    (define current #f)
    (define description #f)
    (define area #f)
    (define previous #f)
    (define last-frame #f)
    (define (display-view model now)
      (set-reduced-motion! tree (or (reduce-motion?) (not (zero? (system-reduced)))))
      ;; Advance the previous targets first. A new transition must never
      ;; inherit the time spent idle before its initiating event.
      (when last-frame (advance! tree (- now last-frame)))
      (set! last-frame now)
      (let ([next (c:safe-area)])
        (unless (and description (eq? model current))
          (set! description (view model))
          (set! current model)
          (set! area #f))
        (let ([dimensions (list (l:x next) (l:y next) (l:width next) (l:height next))])
          (unless (equal? area dimensions)
            (reconcile! tree description next)
            (set! area dimensions))))
      (let ([next (cons (c:display-scale) (snapshot tree))])
        (unless (equal? previous next)
          (for-each (lambda (entry) (apply item! entry)) (cdr next))
          (publish!)
          (set! previous next)))
      (sync-keyboard tree)
      (draw tree)
      (and (animating? tree) (frame-interval)))
    (define (interaction)
      (list (focused tree) (hovered tree) (pressed tree) (cursor tree) (composition tree)))
    (define (route code now)
      (let* ([before (interaction)]
             [message
              (case code
                [(2) ; synthetic taps used by --smoke
                 (input! tree (list 'down (pointer-x) (pointer-y) now))
                 (input! tree (list 'up (pointer-x) (pointer-y) now))]
                [(3) (input! tree '(cancel))]
                [else (input! tree (read-event now))])])
        (values (or (= code 2) message (not (equal? before (interaction)))) message)))
    (c:responsive!)
    (enable!)
    (run-ui initial update display-view on-error route))

  (define run
    (case-lambda
      [(initial update view) (start initial update view #f)]
      [(initial update view on-error) (start initial update view on-error)])))
