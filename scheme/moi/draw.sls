(library (moi draw)
  (export clear rect text center)
  (import (chezscheme) (moi private native))

  (define (center top size color label)
    (text (- 180 (* 4 size (string-length label))) top size color label)))
