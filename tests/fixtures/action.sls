;; The inspector must retain the user's call site across library boundaries.
(library (action)
  (export edit-button)
  (import (chezscheme) (prefix (moi view tree) view/))
  (define-syntax edit-button
    (syntax-rules () [(_ k) (view/button k "Edit" 'open)])))
