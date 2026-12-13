(library (mona model)
  (export sleeve-layout deck-audio-list deck-audio deck-sub-list deck-sub deck-results deck-language
          deck-configured deck-request deck-attached
          deck-light deck-chrome deck-hud deck-tap deck-drag adjust-video seek-offset double-tap?
          deck-picker deck-panel deck-outgoing deck-message local-music deck
          Track Track-source Track-title Track-artist Track-art Track-video? Track-seconds Track-bundled? timecode
          collection current liked? playing? sequence-step adjacent cycle-loop
          add-sources apply-names apply-covers apply-sleeve deck-sleeve toggle-like show-item learn-format next-speed
          make-deck deck-update deck-items deck-id deck-likes deck-filter deck-shuffle
          deck-loop deck-rate deck-gain deck-muted deck-sheet deck-full deck-status
          deck-position deck-duration deck-auto deck-notice deck-history deck-playing-video)
  (import (chezscheme) (moi syntax))

  (defstruct Track [source title artist art video? seconds bundled?])
  (defmodel deck
    [items '()] [id #f] [likes '()] [filter 'all] [shuffle #f]
    [loop 'off] [rate 1] [gain .72] [muted #f] [sheet #f] [full #f]
    [status 'empty] [auto #f] [position 0] [duration 0] [notice #f]
    [light .5] [chrome #t] [hud #f] [tap #f] [drag #f]
    [audio-list '()] [sub-list '()] [audio -1] [sub -1] [results '()]
    [language "en"] [configured #f] [request "en"] [attached #f]
    [picker #f] [panel #f] [outgoing #f] [message #f]
    [history '()] [playing-video #f] [sleeve #f])

  ;; Size for the fully extended record, then center the visible pair.
  (defn sleeve-layout [w h progress]
    (let* ([reach (+ .775 (* .070 (min 1 (max 0 progress))))]
           [size (max 1 (min (/ (- w 12) (+ .845 .467)) (- h 34)))]
           [x (* .5 (- w (* size (+ reach .467))))])
      (values size x (+ x (* size reach)) (* size .467))))

  (defn double-tap? [previous side now]
    (and previous (eq? side (car previous)) (<= 0 (- now (cdr previous)) .32)))
  (defn seek-offset [d side]
    (max 0 (min (deck-duration d) (+ (deck-position d) (if (eq? side 'left) -10 10)))))
  ;; Drag messages contain total displacement. Hold the original level and
  ;; the original half of the video even when the finger crosses the center.
  (defn adjust-video [d side change kind]
    (let* ([left? (eq? side 'left)]
           [initial (if left? (deck-light d) (if (deck-muted d) 0 (deck-gain d)))]
           [start (if (eq? kind 'wheel) initial (or (deck-drag d) initial))]
           [value (min 1 (max 0 (+ start change)))]
           [state (deck-update d [tap #f] [drag (and (eq? kind 'drag) start)]
                    [hud (format "~a  ~a%" (if left? "Brightness" "Volume") (exact (round (* 100 value))))])])
      (if left? (deck-update state [light value])
          (deck-update state [gain value] [muted #f]))))
  (defn timecode [seconds]
    (defn two [n] (if (< n 10) (format "0~a" n) (number->string n)))
    (let* ([n (max 0 (exact (floor seconds)))] [m (div n 60)] [s (two (mod n 60))])
      (if (< m 60) (format "~a:~a" m s)
          (format "~a:~a:~a" (div m 60) (two (mod m 60)) s))))
  (defn current "Find the selected track in the full queue." [(fields deck items id)]
    (find (fn [(fields Track source)] (equal? source id)) items))
  (defn liked? [(fields deck likes) (fields Track source)]
    (and (member source likes) #t))
  (defn playing? [(fields deck auto status)]
    (or auto (eq? status 'playing)))
  (defn local-music "Tracks eligible for M3U export." [(fields deck items)]
    (filter (fn [(fields Track bundled? video?)] (not (or bundled? video?))) items))

  (defn collection [d]
    (bind ([(fields deck items [filter tab]) d])
      (case tab
        [(music) (remp Track-video? items)]
        [(video) (filter Track-video? items)]
        [(liked) (filter (fn [item] (liked? d item)) items)]
        [else items])))
  (defn toggle-like [d]
    (bind ([(fields deck id likes) d])
      (deck-update d [likes (if (member id likes) (remove id likes) (cons id likes))])))
  (defn show-item [d (fields Track source video? seconds) auto?]
    (deck-update d [id source] [position 0] [duration seconds]
      [sleeve (and (equal? (deck-id d) source) (deck-sleeve d))]
      [playing-video video?] [auto auto?] [status 'loading]
      [panel #f] [message #f] [results '()] [attached #f]
      [tap #f] [drag #f] [chrome #t] [hud #f]
      [sheet #f] [notice #f] [full (and (deck-full d) video?)]))
  (defn learn-format [d seconds video?]
    (bind ([old (current d)]
           [(fields Track source title artist art bundled?) old]
           [item (Track source title artist art video? seconds bundled?)])
      (deck-update d [duration seconds] [playing-video video?]
        [items (substq item old (deck-items d))])))
  (defn cycle-loop [loop]
    (case loop [(off) 'all] [(all) 'one] [else 'off]))
  (defn next-speed [speed]
    (cond [(= speed 1) 1.25] [(= speed 1.25) 1.5] [(= speed 1.5) 2]
          [(= speed 2) .75] [else 1]))

  ;; A filter limits playback while it contains the selected item. Changing
  ;; the library view alone never interrupts the playing track.
  (defn adjacent [d offset]
    (let* ([visible (collection d)] [item (current d)]
           [items (if (memq item visible) visible (deck-items d))]
           [index (- (length items) (length (memq item items)))])
      (list-ref items (mod (+ index offset) (length items)))))
  (defn sequence-step "Choose the next track, respecting repeat at natural end of playback." case
    [(d direction) (sequence-step d direction #f)]
    [(d direction automatic?)
     (let* ([item (current d)] [visible (collection d)]
            [items (if (memq item visible) visible (deck-items d))]
            [others (remq item items)] [history (deck-history d)]
            [previous? (and (< direction 0) (deck-shuffle d) (pair? history))]
            [next (cond
                    [(and automatic? (eq? (deck-loop d) 'one)) item]
                    [previous? (find (fn [t] (equal? (Track-source t) (car history))) (deck-items d))]
                    [(and (deck-shuffle d) (pair? others)) (list-ref others (random (length others)))]
                    [(and automatic? (eq? (deck-loop d) 'off) (eq? item (car (last-pair items)))) #f]
                    [else (adjacent d direction)])])
       (and next
            (show-item
              (deck-update d [history
                (cond [previous? (cdr history)]
                      [(and (deck-shuffle d) (not (eq? item next)))
                       (cons (Track-source item) (list-head history (min 63 (length history))))]
                      [else history])])
              next #t)))])

  (defn decode [path]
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
  (defn import-item [path display-name]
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
      (Track path (if (string=? name "") "Untitled" name)
            (if ext (string-append "Local file  ·  " (string-upcase ext)) "Local file")
            #f movie 0 #f)))
  ;; Keep playback, focus and metadata intact when a document provider replies.
  (defn apply-names [d names]
    (defn rename [item]
      (let ([entry (assoc (Track-source item) names)])
        (if (and entry (cdr entry))
            (let ([new (import-item (Track-source item) (cdr entry))])
              (Track (Track-source item) (Track-title new) (Track-artist new) (Track-art item)
                    (if (positive? (Track-seconds item)) (Track-video? item) (Track-video? new))
                    (Track-seconds item) #f))
            item)))
    (deck-update d [items (map rename (deck-items d))]))
  (defn apply-covers [d covers]
    (defn with-cover [item]
      (bind ([(fields Track source title artist video? seconds bundled?) item])
        (if-let [entry (and (not bundled?) (assoc source covers))]
          (Track source title artist (cdr entry) video? seconds #f)
          item)))
    (deck-update d [items (map with-cover (deck-items d))]))
  (defn apply-sleeve [d path images]
    (if (equal? path (deck-id d)) (deck-update d [sleeve images]) d))

  (defn add-sources [d paths]
    (if (null? paths) d
        (let* ([unique (fold-right (fn [p out] (cons p (remove p out))) '() paths)]
               [existing (deck-items d)]
               [added (map (fn [p]
                             (or (find (fn [s] (equal? p (Track-source s))) existing) (import-item p #f)))
                           unique)]
               [rest (remp (fn [s] (member (Track-source s) unique)) existing)])
          (-> d
              (deck-update [items (append added rest)] [filter 'all] [history '()])
              (show-item (car added) #t))))))
