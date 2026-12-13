(library (mona sheet)
  (export sheet-motion library-sheet sliding-panel panel-duration)
  (import (chezscheme) (moi syntax) (prefix (moi ui tree) ui:) (prefix (moi motion) m:))

  (def sheet-motion (m:tween .246 'ease-out))
  (def panel-duration .22)

  (defview sliding-panel [open? x y bottom w h content]
    (ui:slide open?
      [x y (m:tween panel-duration 'ease-out)]
      [x (+ bottom 12) (m:tween .17 'ease-in)]
      (ui:size w h content)))

  (defview library-sheet [open? x y bottom w h content]
    (ui:slide open? [x y sheet-motion] [x (+ bottom 12) sheet-motion]
      (ui:size w h content))))
