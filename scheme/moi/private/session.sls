;; Compile away the development hooks in ordinary builds.
(library (moi private session)
  (export attach poll! refreshed? observe! capture? pick-event! overlay!)
  (import (chezscheme))
  (define-syntax attach
    (syntax-rules ()
      [(_ start initial update view on-error mode)
       (start initial update view on-error mode)]))
  (define-syntax refreshed? (syntax-rules () [(_) #f]))
  (define-syntax capture? (syntax-rules () [(_) #f]))
  (define-syntax pick-event! (syntax-rules () [(_ event) (void)]))
  (define-syntax overlay! (syntax-rules () [(_ draw tree screen) (draw tree screen)]))
  (define-syntax observe! (syntax-rules () [(_ tree view-cell) (void)]))
  (define-syntax poll!
    (syntax-rules ()
      [(_ model send! accept finish) (void)])))
