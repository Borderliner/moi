(library (sona sheet)
  (export sheet-motion library-sheet)
  (import (chezscheme) (prefix (moi ui tree) ui:) (prefix (moi motion) m:))

  (define sheet-motion (m:tween .44 'ease-in-out))

  ;; Keep both endpoints mounted. Reversals start at the actual on-screen
  ;; bounds and a dismissed library no longer accepts input.
  (define (library-sheet open? x y bottom w h content)
    (ui:inert (not open?)
      (ui:transition sheet-motion
        (ui:offset x (if open? y (+ bottom 12)) (ui:size w h content))))))
