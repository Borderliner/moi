(library (tests catalog)
  (export samples demo-deck)
  (import (chezscheme) (sona model))

  (define samples
    (list (song "0.m4a" "Afterglow" "Arden Vale" 0 #f 71 #t)
          (song "1.m4a" "Night Drive" "Neon Atlas" 1 #f 64 #t)
          (song "2.m4a" "Soft Focus" "Mira Sol" 2 #f 62 #t)
          (song "3.m4a" "Low Tide" "Arden Vale" 3 #f 69 #t)
          (song "4.mp4" "Orbit" "Neon Atlas" 4 #t 20 #t)
          (song "5.mp4" "Solar Bloom" "Mira Sol" 5 #t 20 #t)))

  (define (demo-deck)
    (deck-update (make-deck) [items samples] [id (source (car samples))])))
