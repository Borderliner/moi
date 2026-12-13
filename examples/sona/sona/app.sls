(library (sona app)
  (export run-sona)
  (import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
          (prefix (moi layout) l:) (prefix (moi files) fs:) (prefix (moi canvas) c:)
          (prefix (moi playback) p:) (prefix (moi async) a:) (prefix (moi cinema) v:)
          (sona documents) (sona playlist) (sona tracks) (sona subtitles)
          (sona model) (sona view) (sona sheet))

  (define root #f)
  (define (restore initial)
    (guard (e [else initial])
      (set! root (fs:open-root (or (getenv "SONA_STORE") "Sona")))
      (let ([prefs (read (open-input-string (fs:read-text root "settings.scm")))])
        (if (and (list? prefs) (= 2 (length prefs)) (list? (car prefs))
                 (for-all string? (car prefs)) (real? (cadr prefs)) (<= 0 (cadr prefs) 1))
            (deck-update initial [likes (car prefs)] [gain (cadr prefs)])
            initial))))
  (define (save d)
    (guard (e [else #f])
      (when root
        (fs:write-text! root "settings.scm"
          (format "~s" (list (deck-likes d) (deck-gain d)))))))
  (define (volume d)
    (p:volume! (deck-gain d))
    (when (deck-muted d) (v:set-player-muted! #t))
    d)
  (define (failed d)
    (p:hide-video!)
    (when (deck-full d) (p:fullscreen! #f))
    (deck-update d [status 'failed] [auto #f] [full #f]
      [notice "Can’t play this file. Try another track."]))
  (define (open-item d)
    (let ([t (current d)])
      (p:hide-video!)
      (unless (deck-full d) (p:fullscreen! #f))
      (if ((if (bundled? t) p:load-asset! p:load-file!) (source t))
          d (failed d))))
  (define (restore-position d)
    (guard (e [else #f])
      (when (and (deck-playing-video d) (fs:exists? root "watch-later.scm"))
        (let ([mark (read (open-input-string (fs:read-text root "watch-later.scm")))])
          (when (and (pair? mark) (equal? (car mark) (deck-id d))
                     (real? (cdr mark)) (< 0 (cdr mark) (deck-duration d)))
            (p:seek! (cdr mark))
            (fs:remove-file! root "watch-later.scm"))))))
  (define (ready d)
    (let ([s (learn-format d (p:duration) (positive? (l:width (p:video-size))))])
      (volume s)
      (restore-position s)
      (when (and (<= .5 (deck-rate s) 2) (not (= (deck-rate s) 1))) (p:speed! (deck-rate s)))
      (when (deck-auto d) (p:play!))
      (deck-update s [auto #f] [rate (v:player-rate)] [status (if (deck-auto d) 'playing 'paused)])))
  (define (clock d)
    (let ([st (p:status)])
      (cond
        [(eq? (deck-status d) 'failed) d]
        [(eq? st 'failed) (failed d)]
        [(eq? (deck-status d) 'loading)
         (if (memq st '(paused playing)) (ready d) d)]
        [(eq? st 'ended)
         (if (eq? (deck-status d) 'ended) d
             (let ([next (sequence-step d 1 #t)])
               (if next (open-item next)
                   (deck-update d [status 'ended] [position (deck-duration d)]))))]
        [(or (eq? st 'playing) (not (eq? st (deck-status d))))
         (deck-update d [position (min (deck-duration d) (p:position))] [status st])]
        [else d])))
  (define (toggle d)
    (case (deck-status d)
      [(loading) (deck-update d [auto (not (deck-auto d))])]
      [(failed ended) (open-item (show-item d (current d) #t))]
      [(playing) (p:pause!) (deck-update d [status 'paused])]
      [else (p:play!) (deck-update d [status 'playing])]))
  (define (full d active)
    (if (p:fullscreen! active) (deck-update d [full active] [sheet #f] [chrome #t] [light .5] [drag #f] [tap #f] [hud #f]) d))
  (define (act d event)
    (case (car event)
      [(select)
       (let ([item (cadr event)])
         (if (equal? (source item) (deck-id d))
             (toggle (deck-update d [sheet #f]))
             (open-item (show-item d item #t))))]
      [(play) (toggle d)]
      [(previous next)
       (if (and (eq? (car event) 'previous) (> (deck-position d) 3)
                (eq? (deck-status d) 'playing))
           (act d '(seek 0))
           (open-item (sequence-step d (if (eq? 'previous (car event)) -1 1) #f)))]
      [(filter) (deck-update d [filter (cadr event)])]
      [(menu) (deck-update d [panel (cadr event)] [message #f])]
      [(dismiss) (deck-update d [panel #f] [message #f])]
      [(library) (deck-update d [sheet #t])]
      [(back) (if (deck-full d) (full d #f) (deck-update d [sheet #f]))]
      [(expand) (full d (not (deck-full d)))]
      [(like) (let ([s (toggle-like d)]) (save s) s)]
      [(shuffle) (deck-update d [shuffle (not (deck-shuffle d))] [history '()])]
      [(repeat) (deck-update d [loop (cycle-loop (deck-loop d))])]
      [(speed)
       (let ([rate (next-speed (deck-rate d))])
         (p:speed! rate)
         (deck-update d [rate rate]))]
      [(mute)
       (volume (if (zero? (deck-gain d))
                   (deck-update d [muted #f] [gain .72])
                   (deck-update d [muted (not (deck-muted d))])))]
      [(gain) (volume (deck-update d [gain (cadr event)] [muted #f]))]
      [(seek)
       (let ([n (min (max (cadr event) 0) (deck-duration d))])
         (p:seek! n)
         (deck-update d [position n] [status (if (eq? 'ended (deck-status d)) 'paused (deck-status d))]))]
      [else d]))

  ;; Poll the decoder only while preparing or playing. A paused seek gets a
  ;; final redraw once the frame server has had time to deliver the new frame.
  (define (active? d) (memq (deck-status d) '(playing loading)))
  (define (watch d next)
    (cond [(and (active? next) (not (active? d)))
           (m:with-effects next (m:every 'clock (/ 1.0 30)))]
          [(and (active? d) (not (active? next)))
           (m:with-effects next (m:cancel 'clock) (m:after 'settle .22))]
          [else next]))

  (define (import-files d paths replace?)
    (let* ([state (deck-update d [items (if replace? '() (deck-items d))]
                               [panel #f] [picker #f] [message #f])]
           [next (open-item (add-sources state paths))])
      (m:with-effects next
        (m:cancel 'picker)
        (if (active? next) (m:every 'clock (/ 1.0 30)) (m:cancel 'clock))
        (a:perform (cons 'covers paths)
          (lambda (report cancelled?)
            (let loop ([ps paths] [out '()])
              (if (or (null? ps) (cancelled?)) out
                  (let* ([file (car ps)] [thumb (p:cover-art file 120)]
                         [next (cons (cons file thumb) out)])
                    ;; Progress events can coalesce. Include the thumbnails
                    ;; already decoded for this selection in each update.
                    (when (zero? (mod (length out) 8)) (report next))
                    (loop (cdr ps) next))))))
        (a:perform (cons 'names paths)
          (lambda (report cancelled?)
            (map (lambda (path) (cons path (and (not (cancelled?)) (p:display-name path))))
                 paths)) 8))))

  (define (picked d paths)
    (let* ([mode (deck-picker d)] [next (deck-update d [picker #f])])
      (cond
        [(not paths) d]
        [(null? paths) (m:with-effects next (m:cancel 'picker))]
        [(eq? mode 'subtitle)
         (m:with-effects (deck-update next [message "Loading subtitle…"]) (m:cancel 'picker)
           (a:perform 'captions
             (lambda (report cancelled?)
               (or (local-subtitle root (car paths)) "Unsupported subtitle file")) 20))]
        [(eq? mode 'save)
         (let ([files (map source (local-music d))])
           (m:with-effects (deck-update next [message "Saving playlist…"]) (m:cancel 'picker)
             (a:perform 'save-music
               (lambda (report cancelled?) (save-music (car paths) files)) 30)))]
        [(or (eq? mode 'playlist)
             (and (null? (cdr paths)) (member (extension (car paths)) '("m3u" "m3u8"))))
         (m:with-effects (deck-update next [panel 'playlists] [message "Opening playlist…"])
           (m:cancel 'picker)
           (a:perform 'load-music (lambda (report cancelled?) (load-music (car paths) cancelled?)) 45))]
        [else (import-files next paths #f)])))

  (define (using-keys? d)
    (and (deck-full d) (not (deck-panel d)) (not (deck-picker d))
         (memq (deck-status d) '(playing paused ended)) #t))

  (define (handle-player-key d)
    (case (v:player-action)
      [(sync)
       (let ([state (p:status)] [level (v:player-level)])
         (if (not (memq state '(playing paused))) d
             (watch d (deck-update d [status state] [position (p:position)] [rate (v:player-rate)]
                        [gain (if (and (deck-muted d) (zero? level)) (deck-gain d) level)]
                        [muted (or (v:player-muted?) (zero? level))]))))]
      [(leave) (full d #f)]
      [(controls) (deck-update d [chrome (not (deck-chrome d))])]
      [(ontop) (v:toggle-on-top!) d]
      [(queue) (deck-update (full d #f) [sheet #t])]
      [(open) (step d '(open))]
      [(quit) (v:quit!) d]
      [(remember)
       (guard (e [else #f])
         (fs:write-text! root "watch-later.scm" (format "~s" (cons (deck-id d) (p:position)))))
       (v:quit!) d]
      [(next) (watch d (open-item (sequence-step d 1 #f)))]
      [(previous) (watch d (open-item (sequence-step d -1 #f)))]
      [(first) (watch d (open-item (show-item d (car (deck-items d)) #t)))]
      [(last) (watch d (open-item (show-item d (car (last-pair (deck-items d))) #t)))]
      [else d]))

  (define (step d event)
    (m:event-case event
      [(start)
       (ui:system-bars! #f #f)
       (c:window-size! 1040 762)
       (let ([s (restore d)])
         (if (current s) (watch d (open-item (show-item s (current s) #f))) s))]
      [(video-tap side)
       (let ([now (m:seconds)])
         (if (double-tap? (deck-tap d) side now)
             (let* ([next (act d (list 'seek (seek-offset d side)))]
                    [hint (if (eq? side 'left) "−10 s" "+10 s")])
               (m:with-effects (deck-update next [tap #f] [hud hint])
                 (m:cancel 'tap) (m:after 'hud .7) (m:after 'settle .22)))
             (m:with-effects (deck-update d [tap (cons side now)]) (m:after 'tap .33))))]
      [(cancel-drag) (deck-update d [drag #f] [tap #f])]
      [(adjust side delta kind)
       (let ([next (adjust-video d side delta kind)])
         (if (eq? side 'left) (p:brightness! (deck-light next)) (volume next))
         (m:with-effects next (m:cancel 'tap) (m:after 'hud .75)))]
      [(open)
       (if (p:choose!) (m:with-effects (deck-update d [picker 'media]) (m:every 'picker .15)) d)]
      [(pick kind)
       (if (v:pick! kind) (m:with-effects (deck-update d [picker kind]) (m:every 'picker .15)) d)]
      [(folder)
       (if (v:choose-folder!) (m:with-effects d (m:every 'folder .25)) d)]
      [(timer name elapsed)
       (case name
         [(player-keys) (if (using-keys? d) (handle-player-key d) d)]
         [(retire-panel) (deck-update d [outgoing #f])]
         [(refresh-tracks) (if (deck-playing-video d) (refresh-tracks d) d)]
         [(tap)
          (if (and (deck-tap d) (deck-full d))
              (m:with-effects (deck-update d [tap #f] [chrome (not (deck-chrome d))])
                (m:after 'hide 3.2))
              (deck-update d [tap #f]))]
         [(hud) (deck-update d [hud #f])]
         [(hide)
          (if (and (deck-full d) (playing? d) (not (deck-panel d)))
              (deck-update d [chrome #f]) d)]
         [(picker) (picked d (p:selection))]
         [(folder)
          (let ([result (v:folder-result)])
            (if (not result) d
                (let ([state (deck-update d [message (if (equal? result "ready")
                                                        "Folder access granted" "No folder selected")])])
                  (if (and (equal? result "ready") (eq? (deck-panel d) 'tracks)
                           (not (deck-attached d)))
                      (m:with-effects state (m:cancel 'folder) (discover-action root d))
                      (m:with-effects state (m:cancel 'folder))))))]
         [(settle)
          (if (eq? (deck-status d) 'paused)
              (watch d (clock (deck-update d [position (min (deck-duration d) (p:position))])))
              d)]
         [else (watch d (clock d))])]
      [(worker key status value)
       (cond
         [(eq? key 'captions) (track-result d status value)]
         [(eq? key 'load-music)
          (cond [(not (eq? (deck-panel d) 'playlists)) d]
                [(and (eq? status 'done) (pair? value)) (import-files d value #t)]
                [else (deck-update d [message "No accessible audio files found"])])]
         [(eq? key 'save-music)
          (deck-update d [message (if (and (eq? status 'done) value) "Playlist saved" "Couldn’t save playlist")])]
         [(and (eq? key 'sleeve) (eq? status 'done) value)
          (apply-sleeve d (car value) (cdr value))]
         [(and (pair? key) (eq? (car key) 'covers) (memq status '(progress done)))
          (apply-covers d value)]
         [(and (pair? key) (eq? (car key) 'names) (eq? status 'done)) (apply-names d value)]
         [else d])]
      [(pause)
       (save d)
       (when (playing? d) (p:pause!))
       (watch d (deck-update d [auto #f] [status (if (eq? 'playing (deck-status d)) 'paused (deck-status d))]))]
      [(stop) (save d) (p:close!) d]
      [else
       (let ([next (act d event)])
         (if (and (eq? (car event) 'seek) (eq? (deck-status next) 'paused))
             (m:with-effects next (m:after 'settle .22))
             (watch d next)))]))

  ;; Only the selected track needs a large texture. Switching tracks cancels
  ;; the old request even when it came from auto-advance or the shuffle queue.
  (define (update d event)
    (call-with-values
      (lambda ()
        (if (memq (car event) '(tracks select-track online search download language paste-key forget-key))
            (track-action root d event)
            (step d event)))
      (lambda (next . commands)
        (let* ([leaving (and (deck-panel d) (not (deck-panel next)))]
               [next (if leaving (deck-update next [outgoing (deck-panel d)]) next)]
               [path (deck-id next)] [pending (if (null? commands) '() (car commands))]
               [motion (if leaving (cons (m:after 'retire-panel panel-duration) pending) pending)]
               [initial (if (eq? (using-keys? d) (using-keys? next)) motion
                            (begin
                              (v:player-keys! (using-keys? next))
                              (cons (if (using-keys? next) (m:every 'player-keys .035)
                                        (m:cancel 'player-keys)) motion)))]
              [base
               (cond [(and (eq? (deck-status d) 'loading)
                           (memq (deck-status next) '(paused playing))
                           (deck-playing-video next) (not (bundled? (current next))))
                      (cons (discover-action root next) initial)]
                     [(or (not (equal? path (deck-id d))) (eq? (deck-status next) 'loading))
                      (cons (a:cancel 'captions) initial)]
                     [else initial])]
              [effects (if (and (deck-full next) (deck-chrome next)
                                (or (not (deck-full d)) (and (deck-panel d) (not (deck-panel next)))
                                    (memq (car event) '(play seek speed expand))))
                           (cons (m:after 'hide 3.2) base) base)])
          (if (equal? path (deck-id d)) (values next effects)
              (values next
                (cons (if (or (not path) (bundled? (current next))) (a:cancel 'sleeve)
                          (a:perform 'sleeve
                            (lambda (report cancelled?)
                              (let ([cover (p:cover-art path 640)])
                                (and cover (not (cancelled?))
                                     (list path cover (p:cover-art path 18))))) 12))
                      effects)))))))

  (define (run-sona initial)
    (suppress-greeting #t)
    (ui:run-viewport initial update view)))
