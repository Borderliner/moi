(library (moi system)
  (export platform capabilities capability-status linked-modules supports?
          appearance reduced-motion? high-contrast? reduced-transparency? text-scale
          locales locale watch! web-url? open-url! keep-awake!)
  (import (chezscheme) (moi private awake) (prefix (moi private preferences) pref:) (prefix (moi private capabilities) catalog:))

  ;; The host supplies only build-time identifiers. Plain Chez can still
  ;; query a named target, e.g. when running tools or tests.
  (define (provider-modules)
    (if (foreign-entry? "moi_provider_find")
        (let ([lookup (foreign-procedure "moi_provider_find" (string unsigned-32 size_t) void*)])
          (append (if (zero? (lookup "moi.playback.host" 1 1)) '() '(playback))
                  (if (zero? (lookup "moi.metadata" 1 1)) '() '(metadata))))
        '()))
  (define host
    (and (foreign-entry? "moi_system_info")
         (call-with-port (open-string-input-port ((foreign-procedure "moi_system_info" () string)))
           (lambda (port)
             (let loop ()
               (let ([value (read port)])
                 (if (eof-object? value) (provider-modules) (cons value (loop)))))))))
  (define (platform) (and host (car host)))
  (define (linked-modules) (if host (list-copy (cdr host)) '()))
  (define (capabilities) (catalog:names))
  (define capability-status
    (case-lambda
      [(name) (catalog:current-status name (platform))]
      [(name target) (catalog:status name target)]))
  (define (supports? name)
    (catalog:enabled? name (platform) (if host (cdr host) '())))

  (define keep-awake!
    (make-awake-requests
      (and (foreign-entry? "moi_keep_awake")
           (let ([apply-policy (foreign-procedure "moi_keep_awake" (int) int)])
             (lambda (enabled?) (not (zero? (apply-policy (if enabled? 1 0)))))))))

  (define (appearance) (pref:preference 'appearance))
  (define (reduced-motion?) (pref:preference 'motion))
  (define (high-contrast?) (pref:preference 'contrast))
  (define (reduced-transparency?) (pref:preference 'transparency))
  (define (text-scale) (pref:preference 'scale))
  (define (locales) (pref:preferred-locales))
  (define (locale)
    (let ([tags (locales)]) (if (pair? tags) (car tags) "und")))
  (define (watch! enabled?) (pref:watch-preferences! enabled?))

  ;; Hand only web URLs to the system browser. Custom app links still
  ;; arrive separately as (open-url ...), for the app's router to check.
  (define launch (and (foreign-entry? "moi_open_url") (foreign-procedure "moi_open_url" (string) int)))
  (define (digit? c) (char<=? #\0 c #\9))
  (define (letter? c) (or (char<=? #\a c #\z) (char<=? #\A c #\Z)))
  (define (hex? c) (or (digit? c) (char-ci<=? #\a c #\f)))
  (define (web-url? url)
    (define (start prefix)
      (let ([n (string-length prefix)])
        (and (< n (string-length url)) (string-ci=? prefix (substring url 0 n)) n)))
    (define (port? i n)
      (and (< i n) (<= (- n i) 5)
           (let ([s (substring url i n)])
             (and (for-all digit? (string->list s)) (<= 1 (string->number s) 65535)))))
    (define (authority? i end)
      (let loop ([i i] [size 0] [dash? #f])
        (let ([c (and (< i end) (string-ref url i))])
          (cond [(or (not c) (char=? c #\:))
                 (and (> size 0) (not dash?) (or (not c) (port? (+ i 1) end)))]
                [(char=? c #\.) (and (> size 0) (not dash?) (loop (+ i 1) 0 #f))]
                [(and (< size 63) (or (letter? c) (digit? c) (and (> size 0) (char=? c #\-))))
                 (loop (+ i 1) (+ size 1) (char=? c #\-))]
                [else #f]))))
    (and (string? url) (<= (string-length url) 8192)
         (let ([i (or (start "https://") (start "http://"))] [n (string-length url)])
           (and i
             (let scan ([j i])
               (if (and (< j n) (not (memv (string-ref url j) '(#\/ #\? #\#))))
                   (scan (+ j 1))
                   (and (authority? i j)
                        (let tail ([k j])
                          (or (= k n)
                              (let ([c (string-ref url k)])
                                (cond [(char=? c #\%)
                                       (and (< (+ k 2) n) (hex? (string-ref url (+ k 1)))
                                            (hex? (string-ref url (+ k 2))) (tail (+ k 3)))]
                                      [else (and (char<=? #\! c #\~)
                                                 (not (memv c '(#\\ #\" #\< #\> #\^ #\{ #\} #\| #\x60)))
                                                 (tail (+ k 1)))])))))))))))
  (define (open-url! url)
    (and (web-url? url) launch (not (zero? (launch url))))))
