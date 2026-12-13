;; Compile away the development hooks in ordinary builds.
(library (moi private session)
  (export attach poll! refreshed?)
  (import (chezscheme))
  (define-syntax attach
    (syntax-rules ()
      [(_ start initial update view on-error mode)
       (start initial update view on-error mode)]))
  (define-syntax refreshed? (syntax-rules () [(_) #f]))
  (define-syntax poll!
    (syntax-rules ()
      [(_ model accept finish) (void)])))
