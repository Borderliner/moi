;; Compile away the development hooks in ordinary builds.
(library (moi private session)
  (export attach poll! refreshed? observe!)
  (import (chezscheme))
  (define-syntax attach
    (syntax-rules ()
      [(_ start initial update view on-error mode)
       (start initial update view on-error mode)]))
  (define-syntax refreshed? (syntax-rules () [(_) #f]))
  (define-syntax observe! (syntax-rules () [(_ tree view-cell) (void)]))
  (define-syntax poll!
    (syntax-rules ()
      [(_ model send! accept finish) (void)])))
