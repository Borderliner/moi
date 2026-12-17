(library (moi navigation ui)
  (export host tabs dialog bottom-sheet drawer)
  (import (chezscheme) (prefix (moi view tree) tree:) (prefix (moi navigation) n:))

  (define (event nav action data)
    (list 'navigation (n:id (n:current nav)) action data))
  (define (tabs key nav label)
    (apply tree:row key 4 'center
      (map (lambda (tab)
             (tree:selected (eq? tab (n:active-tab nav))
               (tree:button tab (label tab) (event nav 'tab tab))))
           (n:tab-names nav))))

  (define host
    (case-lambda
      [(key nav width render) (host key nav width render 'auto)]
      [(key nav width render direction)
       (unless (and (real? width) (finite? width) (>= width 0) (memq direction '(auto ltr rtl)))
         (error 'host "expected a nonnegative width and auto, ltr or rtl"))
       (let* ([sign (if (eq? direction 'rtl) -1 1)]
              [dx (* width sign)] [p (n:progress nav)] [stack (n:screens nav)]
              [phase (n:transition nav)] [drag? (eq? phase 'drag)]
              [here (car stack)] [below (and (pair? (cdr stack)) (cadr stack))])
         (define (screen visit)
           (tree:stack (n:id visit) 'start 'start
             (tree:backdrop 'background #f)
             (tree:stack 'body 'start 'start (render visit))))
         (define (swipe e)
           (case (car e)
             [(cancel) (event nav 'cancel 0)]
             [(drag drag-end)
              (let* ([delta (* sign (list-ref e 3))] [dy (list-ref e 4)]
                     [value (if (or (< delta (abs dy)) (zero? width)) 0 (min 1 (/ delta width)))])
                (event nav (if (eq? (car e) 'drag) 'drag 'release) value))]
             [else #f]))
         (define active
           (tree:enter-from
             (case phase [(push) dx] [(back) (* -.25 dx)] [(replace tab) (* .12 dx)] [else 0])
             0 (if drag? #f 'move) (tree:offset (* p dx) 0 (screen here))))
         (define layers
           (append
             (cond [(and below drag?)
                    (list (tree:inert #t
                            (tree:offset (* -.25 dx (- 1 p)) 0 (screen below))))]
                   [(n:departing nav)
                    ;; Keep the outgoing screen visible beneath the entry.
                    ;; It never owns focus or intercepts an in-flight tap.
                    (list (tree:inert #t
                            (tree:transition 'move
                              (tree:offset (if (eq? phase 'back) dx (- dx)) 0
                                (screen (n:departing nav))))))]
                   [else '()])
             (list active)
             (if below
                 (list (tree:size (min width 18) #f
                         (tree:gestures swipe (tree:spacer 'back-edge)))) '())))
         (let ([root (tree:direction direction (apply tree:stack key 'start 'start layers))])
           (if (n:can-go-back? nav) (tree:on-back (event nav 'back #f) root) root)))]))

  ;; Keep the base mounted. Exclude it from pointer, keyboard and
  ;; accessibility routing until the overlay is dismissed.
  (define (overlay key base content dismiss style dismiss-on-outside?)
    (define sheet? (eq? style 'sheet))
    (define side? (memq style '(left right)))
    (define page (tree:inert (and content #t) (tree:stack 'page 'start 'start base)))
    (if (not content)
        (tree:inherit-actions base (tree:stack key 'center 'center page))
        (let ([scrim (tree:gestures (lambda (event) (and dismiss-on-outside? (eq? 'tap (car event)) dismiss))
                       (tree:backdrop 'scrim #t))]
              [panel (tree:enter-from (case style [(left) -96] [(right) 96] [else 0])
                       (cond [side? 0] [sheet? 96] [else 24]) 'move
                       (tree:gestures (lambda (event) #f)
                         (tree:constrain-like content (tree:stack 'panel 'center 'center content))))])
          (tree:on-back dismiss
            (tree:stack key (if side? style 'center)
              (if sheet? 'end 'center)
              page scrim panel)))))
  (define dialog
    (case-lambda
      [(key base content dismiss) (dialog key base content dismiss #t)]
      [(key base content dismiss dismiss-on-outside?)
       (unless (boolean? dismiss-on-outside?)
         (error 'dialog "expected a boolean for dismiss-on-outside?" dismiss-on-outside?))
       (overlay key base content dismiss 'dialog dismiss-on-outside?)]))
  (define (bottom-sheet key base content dismiss)
    (overlay key base content dismiss 'sheet #t))
  (define (drawer key base content dismiss side)
    (unless (memq side '(left right)) (error 'drawer "expected left or right" side))
    ;; Physical edge, independent of the language of the base screen.
    (overlay key base content dismiss side #t)))
