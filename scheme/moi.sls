(library (moi)
  (export run define-model event-case effects with-effects extend-effects dispatch after every cancel
          failure? failure-phase failure-event failure-condition
          run-app clear rect text center seconds log-line
          battery accelerometer close-sensor haptic haptic-effect)
  (import (chezscheme) (moi state) (moi draw) (moi device) (moi private loop)
          (only (moi private native) seconds log-line))

  (define (haptic-effect) (lambda (send!) (haptic))))
