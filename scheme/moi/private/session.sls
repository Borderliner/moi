;; Compile away the development hooks in ordinary builds.
(library (moi private session)
  (export attach poll! refreshed? observe! capture? pick-event! sync-capture! paint! motion-time
          paused? visible guard-send)
  (import (chezscheme))
  (define-syntax attach
    (syntax-rules ()
      [(_ start initial update view on-error mode)
       (start initial update view on-error mode)]))
  (define-syntax refreshed? (syntax-rules () [(_) #f]))
  (define-syntax paused? (syntax-rules () [(_) #f]))
  (define-syntax visible (syntax-rules () [(_ live) live]))
  (define-syntax guard-send (syntax-rules () [(_ send!) send!]))
  (define-syntax capture? (syntax-rules () [(_) #f]))
  (define-syntax pick-event! (syntax-rules () [(_ event) (void)]))
  (define-syntax sync-capture! (syntax-rules () [(_ . args) (void)]))
  (define-syntax motion-time (syntax-rules () [(_ now) now]))
  (define-syntax paint!
    (syntax-rules ()
      [(_ painter now reduced? draw tree screen)
       (painter now reduced? (lambda () (draw tree screen)))]))
  (define-syntax observe! (syntax-rules () [(_ tree view-cell) (void)]))
  (define-syntax poll!
    (syntax-rules ()
      [(_ model send! accept finish abandon!) (void)])))
