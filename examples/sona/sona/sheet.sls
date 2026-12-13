(library (sona sheet)
  (export sheet-motion library-sheet sliding-panel panel-duration)
  (import (chezscheme) (prefix (moi ui tree) ui:) (prefix (moi motion) m:))

  (define sheet-motion (m:tween .246 'ease-out))

  (define panel-duration .22)
  (define (sliding-panel open? x y bottom w h content)
    (let ([hidden (+ bottom 12)])
      (ui:inert (not open?)
        (ui:enter-from 0 (- hidden y)
          (m:tween (if open? panel-duration .17) (if open? 'ease-out 'ease-in))
          (ui:offset x (if open? y hidden) (ui:size w h content))))))

  ;; Keep both endpoints mounted. Reversals start at the actual on-screen
  ;; bounds and a dismissed library no longer accepts input.
  (define (library-sheet open? x y bottom w h content)
    (ui:inert (not open?)
      (ui:transition sheet-motion
        (ui:offset x (if open? y (+ bottom 12)) (ui:size w h content))))))
