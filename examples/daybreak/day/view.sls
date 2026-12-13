(library (day view)
  (export view)
  (import (chezscheme) (day model) (day art) (day agenda) (day sheets) (day sky)
          (prefix (moi layout) l:) (prefix (moi ui) ui:) (prefix (moi motion) m:))

  (define (view s screen safe)
    (let* ([modal (or (get s 'leaving) (and (get s 'sheet) s))]
           [aw (l:width screen)] [ah (l:height screen)]
           [top (l:y safe)] [bottom (max 0 (- ah top (l:height safe)))]
           ;; Most controls already have a 20-unit margin. Apply only
           ;; the additional clearance needed for edge gestures or cutouts.
           [gutter (max 0 (- (l:x safe) 20) (- aw (l:x safe) (l:width safe) 20))]
           [w (min 520 (max 1 (- aw (* 2 gutter))))]
           [h (max 1 (- ah top (min 56 bottom)))]
           [hero (max 94 (min 220 (* .275 h) (* w .56)))]
           [items (all-tasks s)] [total (length items)] [done (length (filter done? items))]
           [mode (if (get s 'night) 1 0)] [intro (if (get s 'loaded) 1 0)]
           [tab (case (get s 'filter) [(open) 1] [(done) 2] [else 0])])
      (ui:system-bars! (zero? mode) (zero? mode))
      (let-values ([(board wheel) (agenda s w h hero total done)])
        (ui:themed (forms mode)
          (ui:on-wheel (and (not modal) wheel)
            (ui:on-back (and modal '(back))
              (ui:animate 'time (get s 'wind) (m:tween 18 'linear)
                (ui:animate 'intro intro (m:tween .65 'ease-out)
                  (ui:animate 'night mode (m:tween .47)
                    (ui:animate 'tab tab flow
                      (ui:animate 'progress (if (zero? total) 0 (* intro (/ done total))) flow
                        (ui:stack 'root 'center 'start
                          (landscape (+ top hero) top)
                          (ui:inert modal (at 0 top w h board))
                          (if modal (sheets modal aw ah top bottom w)
                              (ui:spacer 'no-sheet)))))))))))))))
