;; Neither read dependency versions nor allocate event data in standalone apps.
(library (moi private changes)
  (export wrote! rebuilt!)
  (import (chezscheme))
  (define-syntax wrote! (syntax-rules () [(_ . args) (void)]))
  (define-syntax rebuilt! (syntax-rules () [(_ . args) (void)])))
