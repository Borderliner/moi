(import (chezscheme) (prefix (moi) moi:))

(define (update count event)
  (case (car event)
    [(tap) (+ count 1)]
    [else count]))

(define (view count)
  (moi:clear #x111b25)
  (moi:center 281 2 #x9bf1c9 "Hello, moi!")
  (moi:center 340 2 #xeff8f6 (format "Taps  ~a" count)))

(moi:run 0 update view)
