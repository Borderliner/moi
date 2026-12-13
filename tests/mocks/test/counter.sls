(library (test counter)
  (export make-counter counter-count counter-label counter-update)
  (import (chezscheme) (moi state))
  (define-model counter [count 0] [label 'ready]))
