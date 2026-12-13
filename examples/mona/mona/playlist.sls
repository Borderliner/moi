(library (mona playlist)
  (export read-m3u write-m3u extension stem local-path? content?)
  (import (chezscheme) (moi syntax))
  (defn content? [name]
    (and (>= (string-length name) 10) (string=? (substring name 0 10) "content://")))
  (defn dot [name]
    (let loop ([i (- (string-length name) 1)])
      (cond [(<= i 0) #f] [(char=? #\. (string-ref name i)) i]
            [(memv (string-ref name i) '(#\\ #\/)) #f]
            [else (loop (- i 1))])))
  (defn extension [name]
    (if-let [i (dot name)]
      (-> (substring name (+ i 1) (string-length name)) string-downcase)
      ""))
  (defn stem [name] (substring name 0 (or (dot name) (string-length name))))
  (defn trim [s]
    (defn blank [i] (let ([c (string-ref s i)]) (or (char-whitespace? c) (char=? c #\xfeff))))
    (let loop ([lo 0] [hi (string-length s)])
      (cond [(>= lo hi) ""] [(blank lo) (loop (+ lo 1) hi)]
            [(blank (- hi 1)) (loop lo (- hi 1))] [else (substring s lo hi)])))
  ;; Play local audio only. Don't let a playlist open network shares,
  ;; arbitrary URL schemes, nested playlists, or VLC option directives.
  (defn local-path? [s]
    (and (> (string-length s) 0) (<= (string-length s) 8192)
         (not (char=? #\# (string-ref s 0)))
         (not (exists (fn [c] (< (char->integer c) 32)) (string->list s)))
         (or (content? s)
             (and (not (memv (string-ref s 0) '(#\\ #\/)))
                  (let loop ([i 0])
                    (or (= i (string-length s))
                        (and (or (not (char=? #\: (string-ref s i)))
                                 (and (= i 1) (> (string-length s) 2)
                                      (memv (string-ref s 2) '(#\\ #\/))))
                             (loop (+ i 1)))))
                  (member (extension s) '("mp3" "m4a" "aac" "wav" "flac" "ogg" "opus" "wma" "aiff" "ape" "alac" "ac3" "dts"))))))
  (defn read-m3u "Resolve local entries in playlist order, skipping invalid paths." [bytes resolve]
    (let ([input (open-input-string (utf8->string bytes))])
      (let loop ([out '()] [n 0])
        (let ([line (get-line input)])
          (if (or (eof-object? line) (= n 2048))
              (reverse out)
              (let* ([text (trim line)] [valid (local-path? text)]
                     [item (and valid (resolve text))])
                (loop (if item (cons item out) out) (if valid (+ n 1) n))))))))
  (defn write-m3u [paths]
    (let ([out (open-output-string)])
      (display "#EXTM3U\n" out)
      (for-each
        (fn [path]
          (unless (local-path? path) (error 'write-m3u "invalid local music path"))
          (display path out) (newline out))
        paths)
      (string->utf8 (get-output-string out)))))
