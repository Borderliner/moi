(library (sona model)
  (export sleeve-layout deck-audio-list deck-audio deck-sub-list deck-sub deck-results deck-language
          deck-configured deck-request deck-attached
          deck-light deck-chrome deck-hud deck-tap deck-drag adjust-video seek-offset double-tap?
          deck-picker deck-panel deck-outgoing deck-message local-music song source title artist art movie? length-of bundled? timecode title-offset samples
          collection current liked? playing? sequence-step adjacent cycle-loop
          add-sources apply-names apply-covers apply-sleeve deck-sleeve toggle-like show-item learn-format next-speed
          make-deck deck-update deck-items deck-id deck-likes deck-filter deck-shuffle
          deck-loop deck-rate deck-gain deck-muted deck-sheet deck-full deck-status
          deck-position deck-duration deck-auto deck-notice deck-history deck-playing-video)
  (import (chezscheme) (prefix (moi state) m:))

  (define-record-type (track song track?)
    (fields (immutable source source) (immutable title title) (immutable artist artist)
            (immutable art art) (immutable video movie?) (immutable length length-of)
            (immutable bundled bundled?)))
  (define samples
    (list (song "0.m4a" "Afterglow" "Arden Vale" 0 #f 71 #t)
          (song "1.m4a" "Night Drive" "Neon Atlas" 1 #f 64 #t)
          (song "2.m4a" "Soft Focus" "Mira Sol" 2 #f 62 #t)
          (song "3.m4a" "Low Tide" "Arden Vale" 3 #f 69 #t)
          (song "4.mp4" "Orbit" "Neon Atlas" 4 #t 20 #t)
          (song "5.mp4" "Solar Bloom" "Mira Sol" 5 #t 20 #t)))

  (m:define-model deck
    [items samples] [id "0.m4a"] [likes '()] [filter 'all] [shuffle #f]
    [loop 'off] [rate 1] [gain .72] [muted #f] [sheet #f] [full #f]
    [status 'empty] [auto #f] [position 0] [duration 0] [notice #f]
    [light .5] [chrome #t] [hud #f] [tap #f] [drag #f]
    [audio-list '()] [sub-list '()] [audio -1] [sub -1] [results '()]
    [language "en"] [configured #f] [request "en"] [attached #f]
    [picker #f] [panel #f] [outgoing #f] [message #f]
    [history '()] [playing-video #f] [sleeve #f])

  ;; Size for the fully extended record, then center the visible pair.
  (define (sleeve-layout w h progress)
    (let* ([reach (+ .775 (* .070 (min 1 (max 0 progress))))]
           [size (max 1 (min (/ (- w 12) (+ .845 .467)) (- h 34)))]
           [x (* .5 (- w (* size (+ reach .467))))])
      (values size x (+ x (* size reach)) (* size .467))))

  (define (double-tap? previous side now)
    (and previous (eq? side (car previous)) (<= 0 (- now (cdr previous)) .32)))
  (define (seek-offset d side)
    (max 0 (min (deck-duration d) (+ (deck-position d) (if (eq? side 'left) -10 10)))))
  ;; Drag messages contain total displacement. Hold the original level and
  ;; the original half of the video even when the finger crosses the center.
  (define (adjust-video d side change kind)
    (let* ([left? (eq? side 'left)]
           [initial (if left? (deck-light d) (if (deck-muted d) 0 (deck-gain d)))]
           [start (if (eq? kind 'wheel) initial (or (deck-drag d) initial))]
           [value (min 1 (max 0 (+ start change)))]
           [state (deck-update d [tap #f] [drag (and (eq? kind 'drag) start)]
                    [hud (format "~a  ~a%" (if left? "Brightness" "Volume") (exact (round (* 100 value))))])])
      (if left? (deck-update state [light value])
          (deck-update state [gain value] [muted #f]))))
  (define (timecode seconds)
    (define (two n) (if (< n 10) (format "0~a" n) (number->string n)))
    (let* ([n (max 0 (exact (floor seconds)))] [m (div n 60)] [s (two (mod n 60))])
      (if (< m 60) (format "~a:~a" m s)
          (format "~a:~a:~a" (div m 60) (two (mod m 60)) s))))
  ;; Cruise at a steady reading speed, easing into a rest at either end.
  (define (title-offset overflow seconds)
    (if (<= overflow 0) 0
        (let* ([hold 1.45] [travel (max 1.2 (+ .35 (/ overflow 43.0)))]
               [half (+ hold travel)] [cycle (* 2 half)]
               [phase (- seconds (* cycle (floor (/ seconds cycle))))]
               [return? (>= phase half)]
               [t (max 0 (- phase (if return? half 0) hold))]
               [ramp .35] [remaining (- travel t)]
               [span (- travel ramp)]
               [distance (cond [(< t ramp) (/ (* t t) (* 2 ramp))]
                               [(< remaining ramp) (- span (/ (* remaining remaining) (* 2 ramp)))]
                               [else (- t (* .5 ramp))])]
               [x (* overflow (/ distance span))])
          (if return? (- overflow x) x))))
  (define (current d)
    (find (lambda (item) (equal? (source item) (deck-id d))) (deck-items d)))
  (define (liked? d item) (and (member (source item) (deck-likes d)) #t))
  (define (playing? d) (or (deck-auto d) (eq? 'playing (deck-status d))))
  (define (local-music d)
    (filter (lambda (item) (not (or (bundled? item) (movie? item)))) (deck-items d)))
  (define (collection d)
    (case (deck-filter d)
      [(music) (remp movie? (deck-items d))]
      [(video) (filter movie? (deck-items d))]
      [(liked) (filter (lambda (item) (liked? d item)) (deck-items d))]
      [else (deck-items d)]))
  (define (toggle-like d)
    (let ([key (deck-id d)] [likes (deck-likes d)])
      (deck-update d [likes (if (member key likes) (remove key likes) (cons key likes))])))
  (define (show-item d item auto?)
    (deck-update d [id (source item)]
      [sleeve (and (equal? (deck-id d) (source item)) (deck-sleeve d))] [position 0] [duration (length-of item)]
      [playing-video (movie? item)] [auto auto?] [status 'loading]
      [panel #f] [message #f] [results '()] [attached #f]
      [tap #f] [drag #f] [chrome #t] [hud #f]
      [sheet #f] [notice #f] [full (and (deck-full d) (movie? item))]))
  (define (learn-format d seconds video?)
    (let* ([old (current d)] [item (song (source old) (title old) (artist old) (art old)
                                         video? seconds (bundled? old))])
      (deck-update d [duration seconds] [playing-video video?]
        [items (substq item old (deck-items d))])))
  (define (cycle-loop loop)
    (case loop [(off) 'all] [(all) 'one] [else 'off]))
  (define (next-speed speed)
    (cond [(= speed 1) 1.25] [(= speed 1.25) 1.5] [(= speed 1.5) 2]
          [(= speed 2) .75] [else 1]))

  ;; A filter limits playback while it contains the selected item. Changing
  ;; the library view alone never interrupts the playing track.
  (define (adjacent d offset)
    (let* ([visible (collection d)] [item (current d)]
           [items (if (memq item visible) visible (deck-items d))]
           [index (- (length items) (length (memq item items)))])
      (list-ref items (mod (+ index offset) (length items)))))
  (define (sequence-step d direction automatic?)
    (let* ([item (current d)] [visible (collection d)]
           [items (if (memq item visible) visible (deck-items d))]
           [others (remq item items)] [history (deck-history d)]
           [previous? (and (< direction 0) (deck-shuffle d) (pair? history))]
           [next (cond
                   [(and automatic? (eq? (deck-loop d) 'one)) item]
                   [previous? (find (lambda (t) (equal? (source t) (car history))) (deck-items d))]
                   [(and (deck-shuffle d) (pair? others)) (list-ref others (random (length others)))]
                   [(and automatic? (eq? (deck-loop d) 'off) (eq? item (car (last-pair items)))) #f]
                   [else (adjacent d direction)])])
      (and next
           (show-item
             (deck-update d [history
               (cond [previous? (cdr history)]
                     [(and (deck-shuffle d) (not (eq? item next)))
                      (cons (source item) (list-head history (min 63 (length history))))]
                     [else history])])
             next #t))))

  (define (decode path)
    (guard (e [else path])
      (let* ([src (string->utf8 path)] [n (bytevector-length src)] [dst (make-bytevector n)])
        (let loop ([i 0] [j 0])
          (if (= i n)
              (let ([out (make-bytevector j)])
                (bytevector-copy! dst 0 out 0 j) (utf8->string out))
              (let* ([b (bytevector-u8-ref src i)]
                     [code (and (= b 37) (< (+ i 2) n)
                                (string->number (string (integer->char (bytevector-u8-ref src (+ i 1)))
                                                        (integer->char (bytevector-u8-ref src (+ i 2)))) 16))])
                (bytevector-u8-set! dst j (or code b))
                (loop (+ i (if code 3 1)) (+ j 1))))))))
  (define (import-item path display-name)
    (let* ([decoded (or display-name
                        (if (and (>= (string-length path) 10) (string=? (substring path 0 10) "content://"))
                            (decode path) path))]
           [file (let loop ([i (string-length decoded)])
                   (cond [(zero? i) decoded]
                         [(memv (string-ref decoded (- i 1)) '(#\/ #\\ #\:))
                          (substring decoded i (string-length decoded))]
                         [else (loop (- i 1))]))]
           [dot (let loop ([i (string-length file)])
                  (cond [(<= i 1) #f] [(char=? #\. (string-ref file (- i 1))) (- i 1)]
                        [else (loop (- i 1))]))]
           [ext (and dot (string-downcase (substring file (+ dot 1) (string-length file))))]
           [name (if dot (substring file 0 dot) file)]
           [movie (and (member ext '("mp4" "mov" "webm" "mkv" "avi" "m4v" "wmv")) #t)])
      (song path (if (string=? name "") "Untitled" name)
            (if ext (string-append "Local file  ·  " (string-upcase ext)) "Local file")
            #f movie 0 #f)))
  ;; Keep playback, focus and metadata intact when a document provider replies.
  (define (apply-names d names)
    (define (rename item)
      (let ([entry (assoc (source item) names)])
        (if (and entry (cdr entry))
            (let ([new (import-item (source item) (cdr entry))])
              (song (source item) (title new) (artist new) (art item)
                    (if (positive? (length-of item)) (movie? item) (movie? new))
                    (length-of item) #f))
            item)))
    (deck-update d [items (map rename (deck-items d))]))
  (define (apply-covers d covers)
    (define (with-cover item)
      (let ([entry (and (not (bundled? item)) (assoc (source item) covers))])
        (if entry
            (song (source item) (title item) (artist item) (cdr entry)
                  (movie? item) (length-of item) #f)
            item)))
    (deck-update d [items (map with-cover (deck-items d))]))
  (define (apply-sleeve d path images)
    (if (equal? path (deck-id d)) (deck-update d [sleeve images]) d))

  (define (add-sources d paths)
    (if (null? paths) d
        (let* ([unique (fold-right (lambda (p out) (cons p (remove p out))) '() paths)]
               [existing (deck-items d)]
               [added (map (lambda (p)
                             (or (find (lambda (s) (equal? p (source s))) existing) (import-item p #f)))
                           unique)]
               [rest (remp (lambda (s) (member (source s) unique)) existing)])
          (show-item (deck-update d [items (append added rest)] [filter 'all] [history '()])
                     (car added) #t)))))
