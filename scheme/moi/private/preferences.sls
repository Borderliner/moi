(library (moi private preferences)
  (export preference preferred-locales watch-preferences! preferences-changed? glass-allowed?)
  (import (chezscheme))

  ;; Keep plain Chez usable for offline capability queries and tooling.
  (define query (and (foreign-entry? "moi_system_preference")
                     (foreign-procedure "moi_system_preference" (int) double)))
  (define tags (and (foreign-entry? "moi_preferred_locales")
                    (foreign-procedure "moi_preferred_locales" () string)))
  (define (preference kind)
    (case kind
      [(appearance)
       (case (and query (inexact->exact (query 0))) [(1) 'light] [(2) 'dark] [else 'unknown])]
      [(motion) (and query (positive? (query 1)))]
      [(contrast) (and query (positive? (query 2)))]
      [(transparency) (and query (positive? (query 3)))]
      [(scale) (if query (query 4) 1.0)]))

  ;; SDL supplies language and optional region, without a guarantee of
  ;; script information. Preserve order and discard empty entries.
  (define (preferred-locales)
    (let ([s (if tags (tags) "")])
      (let loop ([i 0] [start 0] [out '()])
        (cond
          [(or (= i (string-length s)) (char=? (string-ref s i) #\,))
           (let* ([tag (list->string
                         (map (lambda (c) (if (char=? c #\_) #\- c))
                              (string->list (substring s start i))))]
                  [next (if (or (string=? tag "") (member tag out)) out (cons tag out))])
             (if (= i (string-length s)) (reverse next) (loop (+ i 1) (+ i 1) next)))]
          [else (loop (+ i 1) start out)]))))

  (define (snapshot)
    (cons (preferred-locales) (map preference '(appearance motion contrast transparency scale))))
  (define previous #f)
  (define deadline 0)
  (define (watch-preferences! enabled?)
    (unless (boolean? enabled?) (error 'watch! "expected a boolean" enabled?))
    (set! previous (and enabled? (snapshot)))
    (set! deadline 0))
  (define (preferences-changed? now resumed?)
    (and previous (or resumed? (>= now deadline))
         (let* ([current (snapshot)] [changed? (not (equal? previous current))])
           (set! previous current)
           (set! deadline (+ now .5))
           changed?)))

  ;; Multiple glass surfaces can share a frame. Avoid a registry or
  ;; workspace query for each surface, and never query for solid controls.
  (define glass? #t)
  (define refresh-at 0)
  (define (glass-allowed?)
    (let ([now (real-time)])
      (when (>= now refresh-at)
        (set! glass? (not (or (preference 'transparency) (preference 'contrast))))
        (set! refresh-at (+ now 500)))
      glass?)))
