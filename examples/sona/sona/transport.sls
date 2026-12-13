(library (sona transport)
  (export transport cinema-controls)
  (import (chezscheme) (prefix (moi canvas) c:) (prefix (moi ui) ui:)
          (prefix (moi layout) l:) (sona art) (sona icons) (sona model) (sona waveforms))

  (define (text-width str size font) (l:width (c:measure-text size str font)))

  ;; Keep each rasterized label within the native text and texture limits.
  ;; Prefer splitting between words to preserve shaping and kerning.
  (define (title-parts name size)
    (let* ([limit (min 8000 (max 1024 (c:texture-limit)))]
           [cap (max 8 (exact (floor (/ (- limit 32) (* size (c:display-scale))))))]
           [n (string-length name)])
      (let loop ([i 0])
        (let* ([end (if (<= (- n i) cap) n
                        (let cut ([k (+ i cap)])
                          (cond [(<= k (+ i (div cap 2))) (+ i cap)]
                                [(char-whitespace? (string-ref name (- k 1))) k]
                                [else (cut (- k 1))])))]
               [part (substring name i end)])
          (cons (cons part (c:measure-text size part strong))
                (if (= end n) '() (loop end)))))))

  (define (paint-title node item x y width size)
    (let* ([name (title item)] [parts (title-parts name size)]
           [overflow (- (apply + (map (lambda (p) (l:width (cdr p))) parts)) width)]
           [time (and (positive? overflow)
                      (ui:animation-time (list 'title (source item) name width)))])
      (if (not time)
          (label x y (if (positive? overflow) (fit name size strong width) name) size strong white)
          (let* ([b (ui:node-bounds node)] [offset (title-offset overflow time)]
                 [left (round (+ x (l:x b)))] [right (+ left (floor width))]
                 [fade-left (min 14 (* 2 (floor (max 0 offset))))]
                 [fade-right (min 14 (* 2 (floor (max 0 (- overflow offset)))))])
            ;; Scissors are screen-relative. Feather only the edges with hidden
            ;; text so the first and last letters are fully opaque at rest.
            (define (slice a z alpha)
              (c:with ([clip (bounds a (l:y b) (- z a) (l:height b))] [opacity alpha])
                (let loop ([ps parts] [dx (- x offset)])
                  (unless (null? ps)
                    (let* ([rect (cdar ps)] [end (+ dx (l:width rect))])
                      (when (and (< (+ dx (l:x b)) z) (> (+ end (l:x b)) a))
                        (c:label dx (- y (* .5 (l:height rect))) size white (caar ps) strong))
                      (loop (cdr ps) end))))))
            (slice (+ left fade-left) (- right fade-right) 1)
            (do ([i 0 (+ i 2)]) ((>= i fade-left))
              (slice (+ left i) (+ left i 2) (/ (+ i 1) fade-left)))
            (do ([i 0 (+ i 2)]) ((>= i fade-right))
              (slice (- right i 2) (- right i) (/ (+ i 1) fade-right)))))))

  (define (range-bar key name value high step event color wave)
    (paint
      (lambda (tree node w h)
        (let* ([span (- w 32)] [y (* h .5)] [ratio (/ value high)] [x (+ 16 (* span ratio))]
               [down (eq? node (ui:pressed tree))] [bg #xd2d4d7])
          (when (focus? tree node) (veil .13 3 2 (- w 6) (- h 4) 12 white))
          (if wave
              (let* ([total (min (vector-length wave) (max 10 (exact (floor (/ span 4.6)))))]
                     [pitch (/ span total)] [width (* pitch .58)])
                (do ([i 0 (+ i 1)]) ((= i total))
                  (let* ([n (div (* i (vector-length wave)) total)]
                         [v (vector-ref wave n)] [dx (+ 16 (* pitch (+ i .5)))]
                         [height (+ 4 (min 28 (* .56 (max 0 (- v 28)))))]
                         [past (<= dx x)])
                    (veil (if past 1 .68) (- dx (* .5 width)) (- y (* .5 height))
                          width height (* width .5) (if past color bg))))
                (tile (- x 1.4) (- y 17) 2.8 34 1.4 color)
                (when down (disk x y 6 color)))
              (begin
                (veil .28 16 (- y 2) span 4 2 white)
                (tile 16 (- y 2) (* ratio span) 4 2 color)
                (disk x y (if down 7 5) color)))))
      (ui:slider key name value 0 high step (lambda (v) (list event v)))))

  (define (seek d width show-wave)
    (let* ([item (current d)] [v (deck-position d)] [end (max .01 (deck-duration d))]
           [wave (and show-wave (bundled? item) (not (movie? item))
                      (vector-ref waves (art item)))])
      (ui:disabled (or (zero? (deck-duration d)) (memq (deck-status d) '(loading failed)))
        (range-bar 'seek "Seek in seconds" (min v end) end 1 'seek (accent item) wave))))

  (define (play d)
    (let ([on (playing? d)])
      (button 'play (if on "Pause" "Play") '(play)
        (lambda (tree node w h)
          (let* ([x (* w .5)] [y (* h .5)] [r (* .46 (min w h))]
                 [pad (cond [(eq? node (ui:pressed tree)) -2] [(> (active? tree node) 0) 1.3] [else 0])])
            (when (focus? tree node) (disk x y (+ r 4) (accent (current d))))
            (veil .10 0 0 w h (min x y) white)
            (disk x y (+ r pad) white)
            (glyph (if on 'pause 'play) (+ x (if on 0 1.1)) y (/ r 25) #x172027))))))

  (define (skip direction)
    (icon-button direction (if (eq? direction 'next) "Next" "Previous") (list direction) direction 1.14 white #f))

  (define (controls d w h)
    (let* ([loop (deck-loop d)] [shuf (deck-shuffle d)] [col (accent (current d))]
           [margin (min 39 (* .085 w))] [gap (* .25 (- w (* 2 margin)))] [mid (* .5 w)])
      (ui:stack 'buttons 'start 'center
        (at (- margin 22) 0 44 44 (icon-button 'shuffle "Shuffle" '(shuffle) 'shuffle .96
                                   (if shuf col muted) shuf))
        (at (- mid gap 22) 0 44 46 (skip 'previous))
        (at (- mid (* h .5)) 0 h h (play d))
        (at (+ mid gap -22) 0 44 46 (skip 'next))
        (at (- w margin 22) 0 44 44
          (icon-button 'repeat (format "Repeat ~a" loop) '(repeat)
            (if (eq? loop 'one) 'one 'repeat) .96 (if (eq? loop 'off) muted col)
            (not (eq? loop 'off)))))))

  (define (speed d)
    (button 'speed "Change playback speed" '(speed)
      (lambda (tree node w h)
        (veil (+ .08 (active? tree node)) 0 (- (* h .5) 14) w 28 14 white)
        (center (* w .5) (* .5 h) (format "~a×" (deck-rate d)) 13 medium white))))
  (define (tracks)
    (icon-button 'tracks "Audio and subtitles" '(tracks) 'tracks .96 white #f))
  (define (volume-row d w)
    (let* ([volume (if (deck-muted d) 0 (deck-gain d))] [video (deck-playing-video d)]
           [multi (and video (not (bundled? (current d))))]
           [right (- w (if multi 150 (if video 110 58)))])
      (ui:stack 'volume 'start 'center
        (at -6 0 42 42 (icon-button 'mute (if (zero? volume) "Unmute" "Mute") '(mute)
                         (if (zero? volume) 'silent 'sound) .84 muted #f))
        (at 26 0 (max 1 (- right 30)) 42 (range-bar 'volume-level "Volume" volume 1 .02 'gain white #f))
        (at right 0 56 42 (speed d))
        (if multi (at (- w 89) 0 44 44 (tracks)) (ui:spacer 'no-tracks))
        (if video
            (at (- w 42) 0 44 44 (icon-button 'expand "Fullscreen" '(expand) 'expand .89 white #f))
            (ui:spacer 'no-expand)))))
  (define (transport d w h)
    (let* ([s (current d)] [liked (liked? d s)] [pad (min 28 (* w .071))]
           [inner (- w (* 2 pad))] [compact (< h 253)] [title-size (if (< w 365) 24 28)]
           [y (if compact 78 (* h .35))] [size (if compact 55 (min 70 (* .25 h)))]
           [mid (+ y (* .5 (- h y 16)))] [col (accent s)])
      (ui:stack 'transport 'start 'start
        (paint
          (lambda (tree node w h)
            (glass w h 28 .42)
            (paint-title node s (- pad 1) (if compact 25 32) (max 30 (- inner 49)) title-size)
            (label pad (if compact 47 59)
              (fit (or (deck-notice d) (artist s)) 15 regular (- inner 34)) 15 regular
              (if (deck-notice d) col muted))
            (let* ([t (+ y 27)] [end (timecode (round (deck-duration d)))])
              (label pad t (timecode (deck-position d)) 12 medium muted)
              (label (- w pad (text-width end 12 medium)) t end 12 medium muted)))
          (ui:size w h
            (ui:label 'glass (format "~a, ~a" (title s) (or (deck-notice d) (artist s))))))
        (at (- w pad 39) (if compact 12 20) 46 46
          (icon-button 'like (if liked "Unlike" "Like") '(like)
            (if liked 'filled 'heart) 1.10 (if liked #xff806b white) liked))
        (at (- pad 16) (- y 21) (+ inner 32) 42 (seek d inner #t))
        (at (- pad 5) (- mid (* .5 size)) (+ inner 10) size (controls d (+ inner 10) size))
        (at (- pad 3) (- h 51) (+ inner 6) 44 (volume-row d (+ inner 6))))))

  (define (cinema-controls d w)
    (let* ([multi (not (bundled? (current d)))] [shift (if multi 46 0)]
           [room? (> w 455)])
      (ui:stack 'cinema-controls 'start 'center
        (layer 'bar (lambda (tree node w h) (veil .82 0 0 w h 26 #x10131c)))
        (at 0 0 44 44 (play d))
        (at 50 0 (- w shift (if room? 241 111)) 42 (seek d w #f))
        (if room?
            (at (- w shift 188) 0 135 42
              (layer 'time
                (lambda (tree node w h)
                  (center (* w .5) (* .5 h)
                    (format "~a / ~a" (timecode (deck-position d)) (timecode (round (deck-duration d))))
                    13 medium white))))
            (ui:spacer 'no-time))
        (if multi (at (- w 96) 0 44 44 (tracks)) (ui:spacer 'no-tracks))
        (at (- w 48) 0 44 44 (icon-button 'shrink "Exit fullscreen" '(expand) 'shrink 1 white #f))))))
