(library (sona matches)
  (export track-label movie-title matches search-path valid-key? subtitle-link? trim-key)
  (import (chezscheme) (prefix (moi json) j:))
  ;; LibVLC appends the language or an external file path in brackets.
  ;; Keep the language visible even when the track title is a long release name.
  (define (track-label name)
    (let ([n (string-length name)])
      (let loop ([i (- n 2)])
        (cond [(or (< i 0) (not (char=? #\] (string-ref name (- n 1))))) name]
              [(char=? #\[ (string-ref name i))
               (let ([detail (substring name (+ i 1) (- n 1))])
                 (cond [(string=? detail "") name]
                       [(exists (lambda (c) (memv c '(#\/ #\\))) (string->list detail)) "External file"]
                       [else detail]))]
              [else (loop (- i 1))]))))
  (define (valid-key? key)
    (and (string? key) (<= 16 (string-length key) 128)
         (for-all (lambda (c) (or (char<=? #\A c #\Z) (char<=? #\a c #\z)
                                  (char<=? #\0 c #\9) (memv c '(#\- #\_))))
                  (string->list key))))
  (define (trim-key s)
    (and (string? s)
         (let loop ([lo 0] [hi (string-length s)])
           (cond [(= lo hi) #f]
                 [(char-whitespace? (string-ref s lo)) (loop (+ lo 1) hi)]
                 [(char-whitespace? (string-ref s (- hi 1))) (loop lo (- hi 1))]
                 [else (let ([key (substring s lo hi)]) (and (valid-key? key) key))]))))
  (define (subtitle-link? url)
    (and (string? url)
         (exists (lambda (prefix)
                   (and (> (string-length url) (string-length prefix))
                        (string=? (substring url 0 (string-length prefix)) prefix)))
                 '("https://www.opensubtitles.com/" "https://dl.opensubtitles.org/"
                   "https://api.opensubtitles.com/" "https://dl.opensubtitles.com/"))))
  (define (encode s)
    (let ([out (open-output-string)])
      (for-each (lambda (b)
                  (cond [(or (<= 97 b 122) (<= 48 b 57) (memv b '(45 46 95 126)))
                         (write-char (integer->char b) out)]
                        [(= b 32) (write-char #\+ out)]
                        [else (fprintf out "%~2,'0X" b)]))
                (bytevector->u8-list (string->utf8 (string-downcase s))))
      (get-output-string out)))
  ;; Keep the series and episode, dropping release-group suffixes.
  (define (movie-title name)
    (let* ([text (list->string
                    (map (lambda (c) (if (memv c '(#\. #\_)) #\space c)) (string->list name)))]
           [n (string-length text)])
      (define (digit i) (char-numeric? (string-ref text i)))
      (let loop ([i 0])
        (cond [(> (+ i 6) n) text]
              [(and (char-ci=? #\s (string-ref text i)) (digit (+ i 1)) (digit (+ i 2))
                    (char-ci=? #\e (string-ref text (+ i 3))) (digit (+ i 4)) (digit (+ i 5)))
               (substring text 0 (+ i 6))]
              [else (loop (+ i 1))]))))
  (define (search-path language hash title)
    (string-append "/subtitles?languages=" (encode language)
      (if hash (string-append "&moviehash=" hash) "")
      (if title (string-append "&query=" (encode title)) "")))
  ;; Retain a public file ID and a short label only. Exact fingerprints
  ;; always outrank filename hits, independent of the order of the response.
  (define (matches json lang exact-only?)
    (define (result item)
      (guard (e [else #f])
        (let* ([attrs (j:ref item "attributes")] [files (j:ref attrs "files")]
               [id (j:ref (vector-ref files 0) "file_id")]
               [exact (eq? #t (j:ref attrs "moviehash_match"))]
               [name (j:ref attrs "release")])
          (and (fixnum? id) (> id 0) (equal? lang (j:ref attrs "language"))
               (or exact (not exact-only?)) (= 1 (vector-length files))
               (list id (if (and (string? name) (> (string-length name) 0)) name (format "Subtitle ~a" id))
                     exact (j:ref attrs "download_count" 0))))))
    (let* ([rows (vector->list (j:ref json "data" '#()))]
           [valid (filter values (map result rows))]
           [seen (make-eqv-hashtable)])
      (filter (lambda (hit)
                (and (not (hashtable-contains? seen (car hit)))
                     (begin (hashtable-set! seen (car hit) #t) #t)))
              (list-sort (lambda (a b)
                           (if (eq? (caddr a) (caddr b)) (> (cadddr a) (cadddr b)) (caddr a)))
                         valid)))))
