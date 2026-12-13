(library (mona art)
  (export bounds at paint layer button active? focus? track regular medium strong white muted accent
          tile disk label center fit veil glass artwork art-path)
  (import (chezscheme) (moi syntax) (prefix (moi canvas) c:) (prefix (moi ui) ui:)
          (prefix (moi layout) l:) (mona model))

  (def regular "fonts/Outfit_400Regular.ttf")
  (def medium "fonts/Outfit_500Medium.ttf")
  (def strong "fonts/Outfit_600SemiBold.ttf")
  (def white #xfffbf6)
  (def muted #xd3d4d7)
  (defn accent [item]
    (if (Track-bundled? item)
        (vector-ref '#(#xffa276 #x71e9ea #xffbf83 #xffffb3 #x72f4e3 #xffaf82) (Track-art item))
        #x8cecd8))
  (def bounds l:bounds)
  (defn at [x y w h el] (ui:offset x y (ui:size w h el)))
  (defn track [tree key] (ui:animated (car (ui:nodes tree)) key))
  (defn paint [proc el]
    (ui:paint
      (fn [tree node]
        (let ([b (ui:node-bounds node)])
          (c:with ([translate (l:x b) (l:y b)])
            (proc tree node (l:width b) (l:height b)))))
      el))
  (defview layer [key proc] (paint proc (ui:spacer key)))
  (defview button [key name event proc]
    (paint proc (ui:button key name event)))
  (defn focus? [t n] (and (ui:focus-visible? t) (eq? n (ui:focused t))))
  (defn active? [t n]
    (cond [(eq? n (ui:pressed t)) .20] [(focus? t n) .24] [(eq? n (ui:hovered t)) .105] [else 0]))
  (defn tile [x y w h r color]
    (when (and (positive? w) (positive? h)) (c:rounded-rect (bounds x y w h) r color)))
  (defn veil [alpha x y w h r color]
    (when (> alpha 0) (c:with ([opacity (min 1 alpha)]) (tile x y w h r color))))
  (defn disk [x y r color] (tile (- x r) (- y r) (* 2 r) (* 2 r) r color))
  (defn label [x y text size font color]
    (let ([b (c:measure-text size text font)])
      (c:label x (- y (* .5 (l:height b))) size color text font)))
  (defn center [x y text size font color]
    (let ([b (c:measure-text size text font)])
      (c:label (- x (* .5 (l:width b))) (- y (* .5 (l:height b))) size color text font)))
  (defn fit [str size font available]
    (defn fits? [text] (<= (l:width (c:measure-text size text font)) available))
    (let ([text (substring str 0 (min 64 (string-length str)))])
      (if (fits? text) text
          (let next ([lo 0] [hi (string-length text)])
            (let* ([n (div (+ lo hi) 2)] [head (string-append (substring text 0 n) "…")])
              (cond [(= lo n) head] [(fits? head) (next n hi)] [else (next lo n)]))))))
  (defn art-path [prefix item] (format "art/~a~a.png" prefix (Track-art item)))
  (defn artwork [item x y size small? sleeve]
    (let* ([large (and (not small?) (or (Track-bundled? item) sleeve))]
           [image (cond [(Track-bundled? item) (art-path (if small? "small" "") item)]
                        [large (car sleeve)] [else (Track-art item)])])
      (if image
          (c:masked-image image (if large "art/mask640.png" "art/mask120.png")
                          (bounds x y size size) 'alpha)
          (c:with ([translate x y] [scale (/ size 100) (/ size 100)])
            (tile 0 0 100 100 (if small? 16 6)
                  (c:linear-gradient 'vertical #x355961 #x162231))
            (c:with ([opacity .8])
              (c:svg (if (Track-video? item) "icons/film.svg" "icons/music.svg")
                     (bounds 20 20 60 60) (accent item)))))))
  (defn glass [w h r darkness]
    (let ([b (bounds 1 1 (- w 2) (- h 2))])
      (c:with ([opacity .34]) (c:shadow (bounds 2 6 (- w 4) (- h 4)) r 22 #x020608))
      (veil .4 0 0 w h r
        (c:linear-gradient 'vertical '((0 #xffffff .64) (.48 #xffffff .22) (1 #xffffff .36))))
      (if (ui:transparency?)
          (c:glass b (- r 1) 14 #x10161c darkness)
          (c:rounded-rect b (- r 1) #x172027))
      (tile 1 1 (- w 2) (- h 2) (- r 1)
        (c:linear-gradient 'vertical '((0 #xffffff .11) (.48 #xffffff .035) (1 #x071423 .06)))))))
