;; Source locations and layout accessors belong only to the live compiler.
(library (moi private instrument)
  (export project-clip define-control mark-control bind-tree! bind-layout!)
  (import (chezscheme))
  (meta define (mark-control tag expr) expr)
  (define-syntax define-control (syntax-rules () [(_ . args) (define . args)]))
  (define-syntax project-clip (syntax-rules () [(_ b) b]))
  (define-syntax bind-tree! (syntax-rules () [(_ . args) (void)]))
  (define-syntax bind-layout! (syntax-rules () [(_ . args) (void)])))
