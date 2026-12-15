(import
  (chezscheme)
  (prefix (moi) moi/)
  (prefix (moi canvas) canvas/)
  (prefix (moi layout) layout/))

(define (update count event)
  (case (car event)
    [(tap) (+ count 1)]
    [else count]))

(define (view count)
  (define area (canvas/safe-area))
  (define (line offset size color text)
    (let ([box (canvas/measure-text size text)])
      (canvas/label (+ (layout/x area) (/ (- (layout/width area) (layout/width box)) 2))
                    (+ (layout/y area) (/ (- (layout/height area) (layout/height box)) 2) offset)
                    size color text)))
  (moi/clear #x111b25)
  (line -26 28 #x9bf1c9 "Hello, moi!")
  (line 26 20 #xeff8f6 (format "Taps  ~a" count)))

(canvas/responsive!)
(moi/run 0 update view)
