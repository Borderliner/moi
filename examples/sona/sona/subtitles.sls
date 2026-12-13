(library (sona subtitles)
  (export read-key preferred-language store-key! forget-key! set-language!
          discover find-online get-online local-subtitle)
  (import (chezscheme) (prefix (moi files) f:) (prefix (moi http) h:)
          (prefix (moi cinema) v:) (prefix (moi playback) p:)
          (prefix (moi json) j:) (sona playlist) (sona matches))

  (define host "https://api.opensubtitles.com/api/v1")
  (define (read-key root)
    (guard (e [else #f]) (trim-key (f:read-text root "opensubtitles.key"))))
  (define (store-key! root text)
    (guard (e [else #f])
      (let ([key (trim-key text)])
        (and key (begin (f:write-text! root "opensubtitles.key" key) #t)))))
  (define (forget-key! root)
    (guard (e [else #f]) (f:remove-file! root "opensubtitles.key") #t))
  (define (preferred-language root)
    (guard (e [else "en"])
      (let ([code (f:read-text root "subtitle-language")])
        (if (member code '("en" "fa" "off")) code "en"))))
  (define (set-language! root code) (f:write-text! root "subtitle-language" code))
  (define (request root path body)
    (let* ([key (read-key root)]
           [fields (list (cons "Api-Key" (or key "")) '("User-Agent" . "Sona v0.2.0")
                         '("Accept" . "application/json") '("Content-Type" . "application/json"))]
           [res (and key (h:fetch (if body "POST" "GET") (string-append host path)
                                 fields body 12 2097152))])
      (case (and res (h:status res))
        [(200 201) (j:parse (h:text res))]
        [(#f 401 403) "Check your OpenSubtitles key"]
        [(406 429) "OpenSubtitles limit reached"]
        [else "OpenSubtitles unavailable"])))
  (define (find-online root lang hash query)
    (guard (e [else "Couldn’t reach OpenSubtitles"])
      (let ([reply (request root (search-path lang hash query) #f)])
        (if (string? reply) reply (matches reply lang (not query))))))
  (define (cache-name hash lang)
    (format "caption-~a-~a.srt" (or hash "manual") lang))
  (define (get-online root hash lang id cancelled?)
    (guard (e [else "Subtitle download failed"])
      (let* ([body (j:stringify (j:object (cons "file_id" id) (cons "sub_format" "srt")))]
             [reply (and (not (cancelled?)) (request root "/download" (string->utf8 body)))]
             [link (and (j:object? reply) (j:ref reply "link"))])
        (cond [(string? reply) reply]
              [(or (cancelled?) (not (subtitle-link? link))) "No subtitle file returned"]
              [else
               ;; The temporary download link receives no credentials.
               (let* ([res (h:fetch "GET" link '() #f 15 4194304)]
                      [name (if hash (cache-name hash lang) (format "download-~a.srt" id))] [bytes (h:body res)])
                 (if (and (= 200 (h:status res)) (not (cancelled?))
                          (> (bytevector-length bytes) 12)
                          (let ([in (open-input-string (h:text res))])
                            (let loop ([n 6])
                              (let ([line (get-line in)])
                                (and (not (eof-object? line))
                                     (or (substring-of? "-->" line)
                                         (and (> n 0) (loop (- n 1)))))))))
                     (begin (f:write-bytes! root name bytes) (list 'attach (f:resolve root name)))
                     "Invalid subtitle response"))]))))
  (define (substring-of? part text)
    (let ([n (string-length part)])
      (let loop ([i 0])
        (and (<= (+ i n) (string-length text))
             (or (string=? part (substring text i (+ i n))) (loop (+ i 1)))))))
  (define (local-subtitle root path)
    (let* ([name (p:display-name path)] [ext (and name (extension name))])
      (and (member ext '("srt" "ass" "ssa" "vtt" "sub"))
           (if (content? path)
               (let ([bytes (v:read-document path)] [file (format "selected-~x.~a" (string-hash path) ext)])
                 (and bytes (positive? (bytevector-length bytes))
                      (begin (f:write-bytes! root file bytes) (list 'attach (f:resolve root file)))))
               (list 'attach path)))))
  (define (discover root path embedded? cancelled?)
    (let* ([name (p:display-name path)]
           [sidecar (and name (exists (lambda (suffix)
                            (and (not (cancelled?))
                                 (v:relative-document path (string-append (stem name) suffix))))
                           '(".srt" ".ass" ".ssa" ".vtt" ".sub")))]
           [lang (preferred-language root)])
      (cond [sidecar (local-subtitle root sidecar)]
            [(or embedded? (equal? lang "off") (not (read-key root)) (cancelled?)) #f]
            [else
             (let* ([hash (v:movie-hash path)] [file (and hash (cache-name hash lang))])
               (cond [(not hash) #f]
                     [(f:exists? root file) (list 'attach (f:resolve root file))]
                     [else
                      (let ([results (find-online root lang hash #f)])
                        (and (pair? results) (not (cancelled?))
                             (get-online root hash lang (caar results) cancelled?)))]))]))))
