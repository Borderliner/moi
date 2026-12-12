(import (chezscheme) (prefix (moi) moi:) (prefix (moi canvas) c:)
        (prefix (moi layout) l:))

(define (update count event)
  (case (car event)
    [(tap) (+ count 1)]
    [else count]))

(define (view count)
  (define area (c:safe-area))
  (define (line offset size color text)
    (let ([box (c:measure-text size text)])
      (c:label (+ (l:x area) (/ (- (l:width area) (l:width box)) 2))
               (+ (l:y area) (/ (- (l:height area) (l:height box)) 2) offset)
               size color text)))
  (moi:clear #x111b25)
  (line -26 28 #x9bf1c9 "Hello, moi!")
  (line 26 20 #xeff8f6 (format "Taps  ~a" count)))

(c:responsive!)
(moi:run 0 update view)
