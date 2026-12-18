;; Immutable trajectory data shared by the solver and development inspector.
(library (moi private motion-data)
  (export make-curve curve? curve-kind curve-rate curve-damping
          make-track track-value track-velocity track-target track-origin track-speed track-elapsed track-curve)
  (import (chezscheme))
  (define-record-type curve (fields kind rate damping))
  (define-record-type track (fields value velocity target origin speed elapsed curve)))
