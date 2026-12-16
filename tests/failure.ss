;; Exercise the runtime's exception guard without crashing the native process.
(import (chezscheme) (moi))
(run-app (lambda (now) (error 'draw "draw probe failed"))
         (lambda (x y) (void)))
