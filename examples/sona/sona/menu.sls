(library (sona menu)
  (export menu)
  (import (chezscheme) (prefix (moi ui) ui:) (prefix (moi canvas) c:)
          (prefix (moi layout) l:) (sona model) (sona matches) (sona art) (sona icons))
  (define mint #x8cecd8)
  (define android? (not (eq? (machine-type) 'ta6nt)))
  (define (option title action selected?)
    (list title action selected?))
  (define (folder-option)
    (if android? (list (option "Allow folder access" '(folder) #f)) '()))
  (define (playlist-options d)
    (let ([count (length (local-music d))])
      (append
        (list (option "Open M3U playlist" '(pick playlist) #f))
        (if (zero? count) '()
            (list (option (format "Save ~a song~a as M3U" count (if (= count 1) "" "s")) '(pick save) #f)))
        (folder-option))))
  (define (track-options d)
    (define (entries kind choices id)
      (map (lambda (item i)
             (option (format "~a ~a   ·   ~a" (if (eq? kind 'audio) "Audio" "CC")
                             (+ i 1) (track-label (cdr item)))
                     (list 'select-track kind (car item)) (= id (car item))))
           choices (iota (length choices))))
    (append
      (entries 'audio (deck-audio-list d) (deck-audio d))
      (list (option "Subtitles off" '(select-track subtitle -1) (= -1 (deck-sub d))))
      (entries 'subtitle (deck-sub-list d) (deck-sub d))
      (list (option "Open subtitle file" '(pick subtitle) #f)
            (option "OpenSubtitles" '(online) #f))
      (folder-option)))
  (define (online-options d)
    (if (deck-configured d)
        (append
          (list (option "Search in English" '(search "en") #f)
                (option "Search in Persian" '(search "fa") #f)
                (option (string-append "Auto-download   ·   "
                          (cond [(equal? (deck-language d) "en") "English"]
                                [(equal? (deck-language d) "fa") "Persian"] [else "Off"]))
                        '(language) #f)
                (option "Remove API key" '(forget-key) #f))
          (list (option "Back to tracks" '(tracks) #f)))
        (list (option "Paste API key from clipboard" '(paste-key) #f)
              (option "Back to tracks" '(tracks) #f))))
  (define (search-options d)
    (cons (option "Back to OpenSubtitles" '(online) #f)
      (map (lambda (hit)
             (option (string-append (if (caddr hit) "Exact   ·   " "") (cadr hit))
                     (list 'download (car hit)) #f))
           (if (equal? (deck-message d) "Downloading…") '() (deck-results d)))))
  (define (entry-key entry) (format "~s" (cadr entry)))
  (define (row entry)
    (let ([title (car entry)] [action (cadr entry)] [on? (caddr entry)])
      (ui:selected on?
        (ui:size #f 52
          (button (entry-key entry) title action
            (lambda (tree node w h)
              (let ([col (if on? mint white)])
                (veil (+ (if on? .16 .055) (active? tree node)) 0 2 w (- h 4) 15 (if on? mint white))
                (label 16 (/ h 2) (fit title 15 medium (- w 60)) 15 medium col)
                (if on? (disk (- w 22) (/ h 2) 4 mint)
                    (center (- w 22) (/ h 2) "›" 21 medium muted)))))))))
  (define (menu d screen safe)
    (let* ([section (deck-panel d)]
           [items (case section [(tracks) (track-options d)] [(online) (online-options d)]
                    [(results) (search-options d)] [else (playlist-options d)])]
           [title (case section [(tracks) "Audio & subtitles"] [(online) "OpenSubtitles"]
                    [(results) "Choose a subtitle"] [else "Playlists"])]
           [note (or (deck-message d)
                     (case section
                       [(tracks) "Choose a track or add a file"]
                       [(online) (if (deck-configured d) "Search shares the title and fingerprint" "Key stays on this device")]
                       [(results) "Tap to download and use"]
                       [else "Music only  ·  M3U and M3U8"]))]
           [margin (max 0 (- 16 (min (l:x safe) (- (l:width screen) (l:x safe) (l:width safe)))))]
           [width (min 428 (- (l:width safe) (* 2 margin)))]
           [height (min (- (l:height safe) 22) (+ 122 (* 52 (length items))))]
           [x (+ (l:x safe) (* .5 (- (l:width safe) width)))]
           [y (+ (l:y safe) (* .5 (- (l:height safe) height)))])
      (ui:on-back (case section [(online) '(tracks)] [(results) '(online)] [else '(dismiss)])
        (ui:stack 'menu 'start 'start
          (layer 'night
            (lambda (t n w h)
              (tile 0 0 w h 0 (c:linear-gradient 'vertical #x352333 #x060e18))
              (tile 0 0 w h 0 (c:radial-gradient .18 .27 .8
                                   '((0 #xff935a .35) (.45 #xb04473 .12) (1 #x0e2c36 .19))))))
          (at x y width height
            (ui:stack 'options 'start 'start
              (layer 'base
                (lambda (t n w h)
                  (glass w h 27 .79)
                  (label 22 36 (fit title 24 strong (- w 83)) 24 strong white)
                  (label 22 72 (fit note 14 regular (- w 44)) 14 regular (if (deck-message d) mint muted))))
              (at (- width 60) 14 44 44 (icon-button 'close "Close" '(dismiss) 'close .93 white #f))
              (at 14 96 (- width 28) (max 1 (- height 116))
                (ui:lazy-column section items entry-key row 52)))))))))
