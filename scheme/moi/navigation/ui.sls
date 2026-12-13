(library (moi navigation ui)
  (export host tabs dialog bottom-sheet drawer)
  (import (chezscheme) (prefix (moi ui tree) ui:) (prefix (moi navigation) n:))

  (define (event nav action data)
    (list 'navigation (n:id (n:current nav)) action data))
  (define (tabs key nav label)
    (apply ui:row key 4 'center
      (map (lambda (tab)
             (ui:selected (eq? tab (n:active-tab nav))
               (ui:button tab (label tab) (event nav 'tab tab))))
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
           (ui:stack (n:id visit) 'start 'start
             (ui:backdrop 'background #f)
             (ui:stack 'body 'start 'start (render visit))))
         (define (swipe e)
           (case (car e)
             [(cancel) (event nav 'cancel 0)]
             [(drag drag-end)
              (let* ([delta (* sign (list-ref e 3))] [dy (list-ref e 4)]
                     [value (if (or (< delta (abs dy)) (zero? width)) 0 (min 1 (/ delta width)))])
                (event nav (if (eq? (car e) 'drag) 'drag 'release) value))]
             [else #f]))
         (define active
           (ui:enter-from
             (case phase [(push) dx] [(back) (* -.25 dx)] [(replace tab) (* .12 dx)] [else 0])
             0 (if drag? #f 'move) (ui:offset (* p dx) 0 (screen here))))
         (define layers
           (append
             (cond [(and below drag?)
                    (list (ui:inert #t
                            (ui:offset (* -.25 dx (- 1 p)) 0 (screen below))))]
                   [(n:departing nav)
                    ;; Keep the outgoing screen visible beneath the entry.
                    ;; It never owns focus or intercepts an in-flight tap.
                    (list (ui:inert #t
                            (ui:transition 'move
                              (ui:offset (if (eq? phase 'back) dx (- dx)) 0
                                (screen (n:departing nav))))))]
                   [else '()])
             (list active)
             (if below
                 (list (ui:size (min width 18) #f
                         (ui:gestures swipe (ui:spacer 'back-edge)))) '())))
         (let ([root (ui:direction direction (apply ui:stack key 'start 'start layers))])
           (if (n:can-go-back? nav) (ui:on-back (event nav 'back #f) root) root)))]))

  ;; Keep the base mounted. Exclude it from pointer, keyboard and
  ;; accessibility routing until the overlay is dismissed.
  (define (overlay key base content dismiss style)
    (define sheet? (eq? style 'sheet))
    (define side? (memq style '(left right)))
    (define page (ui:inert (and content #t) (ui:stack 'page 'start 'start base)))
    (if (not content)
        (ui:inherit-actions base (ui:stack key 'center 'center page))
        (let ([scrim (ui:gestures (lambda (event) (and (eq? 'tap (car event)) dismiss))
                       (ui:backdrop 'scrim #t))]
              [panel (ui:enter-from (case style [(left) -96] [(right) 96] [else 0])
                       (cond [side? 0] [sheet? 96] [else 24]) 'move
                       (ui:gestures (lambda (event) #f)
                         (ui:constrain-like content (ui:stack 'panel 'center 'center content))))])
          (ui:on-back dismiss
            (ui:stack key (if side? style 'center)
              (if sheet? 'end 'center)
              page scrim panel)))))
  (define (dialog key base content dismiss)
    (overlay key base content dismiss 'dialog))
  (define (bottom-sheet key base content dismiss)
    (overlay key base content dismiss 'sheet))
  (define (drawer key base content dismiss side)
    (unless (memq side '(left right)) (error 'drawer "expected left or right" side))
    ;; Physical edge, independent of the language of the base screen.
    (overlay key base content dismiss side)))
