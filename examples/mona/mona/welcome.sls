(library (mona welcome)
  (export welcome welcome-action)
  (import (chezscheme) (moi syntax) (prefix (moi ui) ui:) (prefix (moi layout) l:) (prefix (moi canvas) c:)
          (mona art) (mona icons))
  (def peach #xffac80)
  (defview welcome-action [key text event primary?]
    (button key text event
      (fn [tree node w h]
        (let ([color (if primary? #x211622 white)])
          (if primary?
              (tile 0 0 w h (* .5 h) peach)
              (veil .09 0 0 w h (* .5 h) white))
          (veil (active? tree node) 0 0 w h (* .5 h) white)
          (center (* .5 w) (* .5 h) text 16 strong color)))))
  (defview welcome [screen safe]
    (let* ([w (l:width screen)] [h (l:height screen)] [mid (* .5 w)]
           [width (min 314 (- (l:width safe) 48))]
           [x (- mid (* .5 width))] [small? (< (l:height safe) 470)]
           [top (+ (l:y safe) (* .5 (- (l:height safe) (if small? 214 408))))]
           [y (+ top (if small? 14 210))])
      (ui:stack 'welcome 'start 'start
        (layer 'sky
          (fn [t n w h]
            (tile 0 0 w h 0 (c:linear-gradient 'vertical #x352333 #x060e18))
            (tile 0 0 w h 0 (c:radial-gradient .46 .32 .68
                                 '((0 #xff9e69 .48) (.6 #x91334f .13) (1 #x060a10 0))))
            (unless small?
              (let ([cy (+ top 88)])
                (c:image "art/disc.png" (bounds (- mid 87) (- cy 87) 174 174))
                (disk mid cy 39 peach)
                (glyph 'logo mid cy 1.65 #x211622)))
            (center mid y "Mona" 39 strong white)
            (center mid (+ y 39) "Your music and video player" 16 regular muted)))
        (at x (+ y 78) width 53 (welcome-action 'open "Open files" '(open) #t))
        (at x (+ y 142) width 49 (welcome-action 'playlists "Playlists" '(menu playlists) #f))))))
