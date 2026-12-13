(library (sona view)
  (export view)
  (import (chezscheme) (only (moi state) event-case) (prefix (moi ui) ui:) (prefix (moi canvas) c:)
          (prefix (moi layout) l:) (prefix (moi playback) p:) (prefix (moi motion) m:)
          (sona model) (sona menu) (sona welcome) (sona sheet) (sona art) (sona transport) (sona collection) (sona icons))

  (define (landscape item sleeve)
    (layer 'landscape
      (lambda (tree node w h)
        (let ([area (bounds 0 0 w h)])
          (c:backdrop #x0a1018
            (lambda ()
              (let ([wash (if (bundled? item) (art-path "wash" item) (and sleeve (cadr sleeve)))]
                    [thumb (if (bundled? item) (art-path "small" item) (art item))])
                (if wash
                    (c:image wash (bounds (* -.16 w) (* -.16 h) (* 1.32 w) (* 1.32 h)))
                    (c:rectangle area (c:linear-gradient 'vertical #x33535c #x10202b)))
                (when thumb
                  (c:with ([opacity .47])
                    (c:image-region thumb (bounds 29 52 89 67) area))))
              (c:rectangle area
                (c:linear-gradient 'vertical '((0 #x1a0e19 .54) (.38 #x1b1118 .37)
                                               (.78 #x03121b .55) (1 #x02080e .76))))
              (c:rectangle area (c:radial-gradient .26 .41 .74
                                  '((0 #xffbd8a .10) (.6 #x080915 .05) (1 #x040c16 .45))))))))))

  (define (hero d)
    (let ([item (current d)])
      (layer 'sleeve
        (lambda (tree node w h)
          (let-values ([(size x disc-x r) (sleeve-layout w h (track tree 'start))])
            (define cy (* .5 h))
            (define y (- cy (* .5 size) 2))
            (define spin (if (ui:reduced-motion? tree) 0 (* (deck-position d) .7)))
            (c:with ([opacity .68])
              (c:shadow (bounds (- disc-x r) (+ (- cy r) 6) (* 2 r) (* 2 r)) r 14 #x050913))
            (c:image "art/disc.png" (bounds (- disc-x r) (- cy r) (* 2 r) (* 2 r)))
            (c:with ([translate disc-x cy] [rotate spin])
              (c:with ([opacity .6])
                (for-each
                  (lambda (angle)
                    (c:with ([rotate angle])
                      (tile (* .92 r) -1 (* .055 r) 2 1 (accent item))))
                  '(0 .04 .08)))
              (disk 0 0 (* .29 r) (accent item))
              (disk 0 0 (* .035 r) #x17151e)
              (disk 0 (* -.18 r) (* .028 r) #x17151e))
            (c:with ([opacity .68])
              (c:shadow (bounds (+ x 3) (+ y 5) size size) (* .056 size) 13 #x060713))
            (veil .38 (- x 1) (- y 1) (+ size 2) (+ size 2) (* .058 size) white)
            (artwork item x y size #f (deck-sleeve d)))))))

  (define (video d mid height)
    (define (side x) (if (< x mid) 'left 'right))
    (define (adjust kind x dx dy)
      (and (deck-full d)
           (or (deck-drag d) (> (abs dy) (abs dx)))
           (list 'adjust (side (- x dx)) (/ (- dy) (* .72 height)) kind)))
    (ui:gestures
      (lambda (ev)
        (event-case ev
          [(tap x y) (list 'video-tap (side x))]
          [(cancel) '(cancel-drag)]
          [(drag x y dx dy) (adjust 'drag x dx dy)]
          [(drag-end x y dx dy) (adjust 'drag-end x dx dy)]
          [else #f]))
      (ui:paint
        (lambda (tree node)
          (let ([b (ui:node-bounds node)])
            (c:rounded-rect b (if (deck-full d) 0 19) #x07090c)
            (unless (deck-notice d) (p:video! b))))
        (ui:spacer 'video))))
  (define (feedback d w h)
    (layer 'feedback
      (lambda (t n _w _h)
        (when (deck-hud d)
          (let ([x (* .5 w)] [y (* (if (deck-full d) .42 .26) h)])
            (veil .82 (- x 89) (- y 23) 178 46 23 #x0a1018)
            (center x y (deck-hud d) 16 strong white))))))
  (define (heading d w compact?)
    (ui:stack 'heading 'start 'center
      (layer 'mark
        (lambda (tree node w h)
          (glyph 'logo 17 (* .5 h) 1.10 (accent (current d)))
          (label 40 (- (* h .5) 1) "Sona" 28 strong white)))
      (at (- w (if compact? 149 46)) 0 46 46
        (icon-button 'playlists "Playlists" '(menu playlists) 'playlist .96 white #f))
      (if compact?
          (at (- w 100) 0 46 46 (icon-button 'open "Open files" '(open) 'add 1 white #f))
          (ui:spacer 'no-open))
      (if compact?
          (at (- w 46) 0 46 46
            (button 'library "Library" '(library)
              (lambda (t n w h)
                (veil (+ .14 (active? t n)) 1 1 44 44 22 white)
                (glyph 'queue 23 23 .96 white))))
          (ui:spacer 'no-library))))

  (define (player d w h compact? mid)
    (let* ([controls (min 302 (max 220 (* .43 h)))]
           [head (if (< h 585) 46 56)]
           [space (max 1 (- h controls head 14))]
           [vid? (deck-playing-video d)]
           [vh (if vid? (min space (* w 9/16)) space)])
      (ui:stack 'player 'start 'start
        (at 4 0 (- w 8) head (heading d (- w 8) compact?))
        (at 0 (+ head (* .5 (- space vh))) w vh
            (if vid? (video d mid vh) (hero d)))
        (at 0 (- h controls) w controls (transport d w controls)))))

  (define (view d screen safe)
    ;; The document picker can return before the window insets have settled.
    (cond [(or (< (l:width safe) 210) (< (l:height safe) 160))
           (layer 'pending-size (lambda (tree node w h) (tile 0 0 w h 0 #x060e18)))]
          [else (stage d screen safe)]))
  (define (stage d screen safe)
    (let* ([panel (deck-panel d)]
           [item (current d)]
           [tab (case (deck-filter d) [(all) 0] [(music) 1] [(video) 2] [else 3])]
           [back (case panel [(online) '(tracks)] [(results) '(online)]
                   [else (if panel '(dismiss) (and (or (deck-full d) (deck-sheet d)) '(back)))])])
      (ui:with ([ui:on-back back]
                [ui:on-wheel (and (deck-full d) (not panel)
                              (lambda (dy px py)
                                (and (not (zero? dy))
                                     (list 'adjust (if (< px (* .5 (l:width screen))) 'left 'right)
                                           (* .05 dy) 'wheel))))]
                [ui:animate 'dialog (if panel 1 0) (m:tween .18 'ease-out)]
                [ui:animate 'sheet (if (deck-sheet d) 1 0) sheet-motion]
                [ui:animate 'start (if (playing? d) 1 0) (m:spring 2.4 .79)]
                [ui:animate 'favorite (if (and item (liked? d item)) 1 0) (m:spring 3.8 .48)]
                [ui:animate 'tab tab (m:spring 3.9 .96)])
        (ui:stack 'stage 'start 'start
          (ui:inert panel (if item (player-view d screen safe) (welcome screen safe)))
          (if (or panel (deck-outgoing d)) (menu d screen safe) (ui:spacer 'no-menu))))))
  (define (player-view d screen safe)
    (let* ([sw (l:width screen)] [sh (l:height screen)]
           ;; Interior padding already clears the Android edge gestures.
           [left (max 0 (- (l:x safe) 20))]
           [edge (max 0 (- sw (l:x safe) (l:width safe) 20))]
           [w (- sw left edge)] [h (l:height safe)] [top (l:y safe)]
           [two (and (>= w 764) (> h 458))]
           [pad (if two (min 42 (* .04 w)) (max 0 (- (min 20 (* sw .047)) (min left edge))))]
           [body (min (if two 1120 530) (- w (* 2 pad)))]
           [gap (if two (min 54 (* w .044)) 0)]
           [right (if two (min 465 (* .44 body)) 0)]
           [deck (- body gap right)] [x (+ left (* .5 (- w body)))]
           [ah (min 840 (max 330 (- h (if two 54 24))))]
           [y (+ top (max 0 (* .5 (- h ah))))])
        (if (deck-full d)
            (ui:stack 'cinema 'start 'start
              (layer 'black (lambda (tree node w h) (tile 0 0 w h 0 0)))
              (at 0 0 sw sh (video d (* .5 sw) sh))
              (sliding-panel (deck-chrome d) (+ left 14) (+ top h -64) sh (- w 28) 54
                             (cinema-controls d (- w 28)))
              (feedback d sw sh))
            (ui:stack 'main 'start 'start
              (landscape (current d) (deck-sleeve d))
              (ui:inert (deck-sheet d) (at x y deck ah (player d deck ah (not two) (+ x (* .5 deck)))))
              (feedback d sw sh)
              (layer 'dimmer
                (lambda (tree node w h)
                  (veil (* .55 (track tree 'sheet)) 0 0 w h 0 #x060911)))
              (if (and two (not (deck-sheet d)))
                  (at (+ x deck gap) y right ah (shelf d right ah #f))
                  (library-sheet (deck-sheet d) x y sh body ah (shelf d body ah #t))))))))
