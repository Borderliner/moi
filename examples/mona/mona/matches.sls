(library (mona matches)
  (export movie-title matches search-path valid-key? subtitle-link? trim-key)
  (import (chezscheme) (moi syntax) (prefix (moi json) j:))
  (defn valid-key? [key]
    (and (string? key) (<= 16 (string-length key) 128)
         (for-all (fn [c] (or (char<=? #\A c #\Z) (char<=? #\a c #\z)
                                  (char<=? #\0 c #\9) (memv c '(#\- #\_))))
                  (string->list key))))
  (defn trim-key [s]
    (and (string? s)
         (let loop ([lo 0] [hi (string-length s)])
           (cond [(= lo hi) #f]
                 [(char-whitespace? (string-ref s lo)) (loop (+ lo 1) hi)]
                 [(char-whitespace? (string-ref s (- hi 1))) (loop lo (- hi 1))]
                 [else (let ([key (substring s lo hi)]) (and (valid-key? key) key))]))))
  (defn subtitle-link? [url]
    (and (string? url)
         (exists (fn [prefix]
                   (and (> (string-length url) (string-length prefix))
                        (string=? (substring url 0 (string-length prefix)) prefix)))
                 '("https://www.opensubtitles.com/" "https://dl.opensubtitles.org/"
                   "https://api.opensubtitles.com/" "https://dl.opensubtitles.com/"))))
  (defn encode [s]
    (let ([out (open-output-string)])
      (for-each (fn [b]
                  (cond [(or (<= 97 b 122) (<= 48 b 57) (memv b '(45 46 95 126)))
                         (write-char (integer->char b) out)]
                        [(= b 32) (write-char #\+ out)]
                        [else (fprintf out "%~2,'0X" b)]))
                (bytevector->u8-list (string->utf8 (string-downcase s))))
      (get-output-string out)))
  ;; Keep the series and episode, dropping release-group suffixes.
  (defn movie-title [name]
    (let* ([text (list->string
                    (map (fn [c] (if (memv c '(#\. #\_)) #\space c)) (string->list name)))]
           [n (string-length text)])
      (defn digit [i] (char-numeric? (string-ref text i)))
      (let loop ([i 0])
        (cond [(> (+ i 6) n) text]
              [(and (char-ci=? #\s (string-ref text i)) (digit (+ i 1)) (digit (+ i 2))
                    (char-ci=? #\e (string-ref text (+ i 3))) (digit (+ i 4)) (digit (+ i 5)))
               (substring text 0 (+ i 6))]
              [else (loop (+ i 1))]))))
  (defn search-path [language hash title]
    (string-append "/subtitles?languages=" (encode language)
      (if hash (string-append "&moviehash=" hash) "")
      (if title (string-append "&query=" (encode title)) "")))
  ;; Retain a public file ID and a short label only. Exact fingerprints
  ;; always outrank filename hits, independent of the order of the response.
  (defn matches [json lang exact-only?]
    (defn result [item]
      (guard (e [else #f])
        (let* ([attrs (j:ref item "attributes")] [files (j:ref attrs "files")]
               [id (j:ref (vector-ref files 0) "file_id")]
               [exact (eq? #t (j:ref attrs "moviehash_match"))]
               [name (j:ref attrs "release")])
          (and (fixnum? id) (> id 0) (equal? lang (j:ref attrs "language"))
               (or exact (not exact-only?)) (= 1 (vector-length files))
               (list id (if (and (string? name) (> (string-length name) 0)) name (format "Subtitle ~a" id))
                     exact (j:ref attrs "download_count" 0))))))
    (defn earlier? [(list _ _ exact-a? count-a) (list _ _ exact-b? count-b)]
      (if (eq? exact-a? exact-b?) (> count-a count-b) exact-a?))
    (let ([seen (make-eqv-hashtable)])
      (defn first-hit? [(list id _ _ _)]
        (and (not (hashtable-contains? seen id))
             (begin (hashtable-set! seen id #t) #t)))
      (->> (j:ref json "data" '#())
           vector->list
           (map result)
           (filter values)
           (list-sort earlier?)
           (filter first-hit?)))))
