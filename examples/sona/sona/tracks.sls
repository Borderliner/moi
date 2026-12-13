(library (sona tracks)
  (export refresh-tracks track-action discover-action track-result)
  (import (chezscheme) (prefix (moi) m:) (prefix (moi async) a:) (prefix (moi cinema) v:)
          (prefix (moi playback) p:) (prefix (moi clipboard) clip:)
          (sona model) (sona matches) (sona subtitles))

  (define (refresh-tracks d)
    (deck-update d [audio-list (v:audio-tracks)] [sub-list (v:subtitle-tracks)]
                   [audio (v:audio-track)] [sub (v:subtitle-track)]))
  (define (discover-action root d)
    (let ([path (deck-id d)] [embedded? (pair? (v:subtitle-tracks))])
      (a:perform 'captions (lambda (report cancelled?)
                             (discover root path embedded? cancelled?)) 45)))
  (define (track-action root d event)
    (define (configure text)
      (deck-update d [panel 'online] [message text]
                     [language (preferred-language root)] [configured (and (read-key root) #t)]))
    (case (car event)
      [(tracks) (p:hide-video!) (refresh-tracks (deck-update d [panel 'tracks] [message #f]))]
      [(select-track)
       (let* ([audio? (eq? 'audio (cadr event))] [id (caddr event)]
              [ok ((if audio? v:select-audio! v:select-subtitle!) id)])
         (values
           (deck-update d [message (if ok "Track selected" "Track unavailable")]
                          [audio (if (and ok audio?) id (deck-audio d))]
                          [sub (if (or (not ok) audio?) (deck-sub d) id)])
           (cons (m:after 'refresh-tracks .45) (if audio? '() (list (a:cancel 'captions))))))]
      [(online) (configure #f)]
      [(paste-key) (configure (if (store-key! root (clip:read-text)) "API key saved" "Copy your API key first"))]
      [(forget-key) (forget-key! root) (m:with-effects (configure #f) (a:cancel 'captions))]
      [(language)
       (let* ([lang (deck-language d)]
              [next (cond [(equal? lang "en") "fa"] [(equal? lang "fa") "off"] [else "en"])])
         (set-language! root next)
         (m:with-effects (configure "Auto-download uses exact matches") (a:cancel 'captions)))]
      [(search)
       (let ([path (deck-id d)] [lang (cadr event)] [query (movie-title (title (current d)))])
         (m:with-effects (deck-update d [request lang] [message "Searching…"])
           (a:perform 'captions
             (lambda (report cancelled?)
               (let* ([hash (v:movie-hash path)]
                      [items (find-online root lang hash query)])
                 (cond [(string? items) items] [(null? items) "No matching subtitles"]
                       [else (list 'results items)]))) 25)))]
      [(download)
       ;; Keep manual alternatives separate from the automatic fingerprint cache.
       (let ([lang (deck-request d)] [id (cadr event)])
         (m:with-effects (deck-update d [message "Downloading…"])
           (a:perform 'captions
             (lambda (report cancelled?) (get-online root #f lang id cancelled?)) 35)))]))
  (define (track-result d status result)
    (cond
      [(not (eq? status 'done)) (deck-update d [message "Couldn’t load subtitles"])]
      [(string? result) (deck-update d [message result])]
      [(not (pair? result)) d]
      [(eq? (car result) 'results)
       (if (eq? (deck-panel d) 'online)
           (deck-update d [panel 'results] [results (cadr result)] [message #f]) d)]
      [(equal? (deck-attached d) (cadr result)) (deck-update d [message "Subtitle already loaded"])]
      [else
       (let ([ok (v:attach-subtitle! (cadr result))])
         (m:with-effects
           (deck-update d [attached (if ok (cadr result) (deck-attached d))]
                          [message (if ok "Subtitle added" "Couldn’t add subtitle")]
                          [panel (if (eq? (deck-panel d) 'results) 'tracks (deck-panel d))])
           (m:after 'refresh-tracks .55)))])))
