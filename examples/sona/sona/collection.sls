(library (sona collection)
  (export shelf add-files)
  (import (chezscheme) (prefix (moi canvas) c:) (prefix (moi layout) l:) (prefix (moi ui) ui:)
          (sona art) (sona model) (sona icons))

  (define (add-files)
    (button 'open "Open files" '(open)
      (lambda (tree node w h)
        (let ([r (* .5 h)])
          (veil (+ .12 (active? tree node)) 0 0 w h r white)
          (glyph 'add 20 r .79 white)
          (label 34 r "Open files" 15 medium white)))))

  (define (tab-row d w)
    (let ([span (/ (- w 8) 4)] [accent-color (accent (current d))])
      (define (slide tree) (max 0 (min 3 (track tree 'tab))))
      (define (tab n kind name)
        (at (+ 4 (* n span)) 0 span 42
          (ui:selected (eq? kind (deck-filter d))
            (button kind name (list 'filter kind)
              (lambda (tree node w h)
                (let* ([b (ui:node-bounds node)] [delta (* span (- (slide tree) n))]
                       [size (if (< w 76) 13 14)]
                       [active (or (focus? tree node) (eq? node (ui:hovered tree)))]
                       [down (eq? node (ui:pressed tree))])
                  ;; The labels never move. Reveal dark ink only where the
                  ;; shared pill is currently passing under each label.
                  (center (* .5 w) (* .5 h) name size medium
                          (cond [down white] [active accent-color] [else #xd6d2d7]))
                  (when (< (abs delta) span)
                    (c:with ([clip (bounds (+ (l:x b) delta) (l:y b) span h)])
                      (center (* .5 w) (* .5 h) name size medium
                              (if (or down active) #x000000 #x22202b))))))))))
      (ui:stack 'filter-tabs 'start 'center
        (layer 'rail
          (lambda (tree node width height)
            (veil .35 0 0 width height (* height .5) #x07091a)
            (tile (+ 4 (* span (slide tree))) 4 span (- height 8) 17 accent-color)))
        (tab 0 'all "All") (tab 1 'music "Music") (tab 2 'video "Videos") (tab 3 'liked "Liked"))))

  (define (row d item h)
    (let* ([selected (equal? (deck-id d) (source item))]
           [playing (and selected (playing? d))] [col (accent (current d))]
           [duration (length-of item)] [video (movie? item)])
      (ui:selected selected
        (ui:size #f h
          (button (source item) (format "~a, ~a, ~a" (title item) (artist item) (if video "video" "music"))
            (list 'select item)
            (lambda (tree node w h)
              (let* ([cy (* .5 h)] [size (min 54 (- h 18))] [tx (+ size 25)]
                     [long? (>= duration 3600)] [right (+ (if (< w 310) 60 78) (if long? 17 0))] [avail (- w tx right)])
                (veil (+ (if selected .12 0) (active? tree node)) 0 3 w (- h 6) 16 white)
                (artwork item 12 (- cy (* .5 size)) size #t #f)
                (when selected
                  (veil .53 12 (- cy (* .5 size)) size size (* size .17) #x10131c)
                  (if playing
                      (playing-bars (+ 12 (* size .5)) cy
                        (if (ui:reduced-motion? tree) 0 (deck-position d)) white)
                      (glyph 'play (+ 13 (* size .5)) cy .68 white)))
                (label tx (- cy 10) (fit (title item) 17 medium avail) 17 medium (if selected col white))
                (label tx (+ cy 11) (fit (artist item) 14 regular avail) 14 regular muted)
                (when (and (>= w 310) (or video (liked? d item)))
                  (glyph (if video 'film 'filled) (- w (if long? 80 63)) cy .67 (if video muted #xff927d)))
                (let* ([label (if (> duration 0) (timecode (round duration)) "—")])
                  (center (- w (if long? 40 31)) cy label 13 medium (if selected col muted))))))))))

  (define (shelf d w h sheet?)
    (let* ([pad (if (< w 355) 12 20)] [width (- w (* pad 2))]
           [y 123] [space (max 1 (- h y 16))] [items (collection d)]
           [row-h (min 84 (max 64 (/ space 6)))])
      (ui:stack 'shelf 'start 'start
        (layer 'frost
          (lambda (tree node w h)
            (glass w h 28 (if sheet? .72 .49))
            (label (+ pad 5) 36 "Library" 26 strong white)
            (let ([x (+ pad 102)])
              (veil .12 x 24 31 24 12 white)
              (center (+ x 15) 36 (number->string (length (deck-items d))) 13 medium white))))
        (if sheet?
            (at (- w pad 40) 14 44 44 (icon-button 'close "Close library" '(back) 'close 1 white #f))
            (at (- w pad 119) 16 117 40 (add-files)))
        (at pad 70 width 42 (tab-row d width))
        (at (- pad 5) y (+ width 10) space
          (if (null? items)
              (layer 'empty
                (lambda (tree node w h)
                  (glyph 'heart (* .5 w) (- (* .44 h) 32) 1.6 muted)
                  (center (* .5 w) (* .44 h) "No favorites yet" 19 medium white)
                  (center (* .5 w) (+ (* .44 h) 27) "Tap the heart on a track to save it." 14 regular muted)))
              (ui:lazy-column (deck-filter d) items source
                (lambda (item) (row d item row-h)) row-h)))))))
