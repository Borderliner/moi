;; Erase the measurement boundaries entirely outside the development host.
(library (moi private trace)
  (export begin-frame! measure built finish-frame!)
  (import (chezscheme))
  (define-syntax begin-frame! (syntax-rules () [(_) (void)]))
  (define-syntax finish-frame! (syntax-rules () [(_) (void)]))
  (define-syntax measure (syntax-rules () [(_ field body ...) (begin body ...)]))
  (define-syntax built (syntax-rules () [(_ field thunk) thunk])))
