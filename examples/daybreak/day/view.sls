(library (day view)
  (export view)
  (import (chezscheme) (day model) (day art) (day agenda) (day sheets)
          (prefix (moi layout) l:) (prefix (moi ui) ui:) (prefix (moi motion) m:))

  (define (view s area)
    (let* ([modal (or (get s 'leaving) (and (get s 'sheet) s))]
           [aw (l:width area)] [w (max 290 (min 520 aw))] [h (max 300 (l:height area))]
           [hero (max 106 (min 227 (* .275 h) (* w .56)))]
           [items (all-tasks s)] [total (length items)] [done (length (filter done? items))]
           [mode (if (get s 'night) 1 0)] [intro (if (get s 'loaded) 1 0)]
           [tab (case (get s 'filter) [(open) 1] [(done) 2] [else 0])])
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
                          (ui:disabled modal (ui:size w h board))
                          (if modal (sheets modal w h) (ui:spacer 'no-sheet)))))))))))))))
