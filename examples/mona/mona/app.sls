(library (mona app)
  (export run-mona)
  (import (chezscheme) (moi syntax) (prefix (moi) m:) (prefix (moi ui) ui:)
          (prefix (moi layout) l:) (prefix (moi files) fs:) (prefix (moi canvas) c:)
          (prefix (moi playback) p:) (prefix (moi async) a:) (prefix (moi cinema) v:)
          (mona documents) (mona playlist) (mona tracks) (mona subtitles)
          (mona model) (mona view) (mona sheet))

  (def root #f)
  (defn restore [initial]
    (guard (e [else initial])
      (set! root (fs:open-root (or (getenv "MONA_STORE") "Mona")))
      (let ([prefs (read (open-input-string (fs:read-text root "settings.scm")))])
        (if (and (list? prefs) (= 2 (length prefs)) (list? (car prefs))
                 (for-all string? (car prefs)) (real? (cadr prefs)) (<= 0 (cadr prefs) 1))
            (deck-update initial [likes (car prefs)] [gain (cadr prefs)])
            initial))))
  (defn save [(fields deck likes gain)]
    (guard (e [else #f])
      (when root
        (fs:write-text! root "settings.scm" (format "~s" (list likes gain))))))
  (defn volume [d]
    (p:volume! (deck-gain d))
    (when (deck-muted d) (v:set-player-muted! #t))
    d)
  (defn failed [d]
    (p:hide-video!)
    (when (deck-full d) (p:fullscreen! #f))
    (deck-update d [status 'failed] [auto #f] [full #f]
      [notice "Can’t play this file. Try another track."]))
  (defn open-item [d]
    (let ([t (current d)])
      (p:hide-video!)
      (unless (deck-full d) (p:fullscreen! #f))
      (if ((if (Track-bundled? t) p:load-asset! p:load-file!) (Track-source t))
          d (failed d))))
  (defn restore-position [d]
    (guard (e [else #f])
      (when (and (deck-playing-video d) (fs:exists? root "watch-later.scm"))
        (let ([mark (read (open-input-string (fs:read-text root "watch-later.scm")))])
          (when (and (pair? mark) (equal? (car mark) (deck-id d))
                     (real? (cdr mark)) (< 0 (cdr mark) (deck-duration d)))
            (p:seek! (cdr mark))
            (fs:remove-file! root "watch-later.scm"))))))
  (defn ready [d]
    (let ([s (learn-format d (p:duration) (positive? (l:width (p:video-size))))])
      (volume s)
      (restore-position s)
      (when (and (<= .5 (deck-rate s) 2) (not (= (deck-rate s) 1))) (p:speed! (deck-rate s)))
      (when (deck-auto d) (p:play!))
      (deck-update s [auto #f] [rate (v:player-rate)] [status (if (deck-auto d) 'playing 'paused)])))
  (defn clock [d]
    (let ([st (p:status)])
      (cond
        [(eq? (deck-status d) 'failed) d]
        [(eq? st 'failed) (failed d)]
        [(eq? (deck-status d) 'loading)
         (if (memq st '(paused playing)) (ready d) d)]
        [(eq? st 'ended)
         (if (eq? (deck-status d) 'ended) d
             (if-let [next (sequence-step d 1 #t)]
               (open-item next)
               (deck-update d [status 'ended] [position (deck-duration d)])))]
        [(or (eq? st 'playing) (not (eq? st (deck-status d))))
         (deck-update d [position (min (deck-duration d) (p:position))] [status st])]
        [else d])))
  (defn toggle [d]
    (case (deck-status d)
      [(loading) (deck-update d [auto (not (deck-auto d))])]
      [(failed ended) (open-item (show-item d (current d) #t))]
      [(playing) (p:pause!) (deck-update d [status 'paused])]
      [else (p:play!) (deck-update d [status 'playing])]))
  (defn full [d active]
    (if (p:fullscreen! active) (deck-update d [full active] [sheet #f] [chrome #t] [light .5] [drag #f] [tap #f] [hud #f]) d))
  (defevent act [d event]
    [(select item)
     (if (equal? (Track-source item) (deck-id d))
         (toggle (deck-update d [sheet #f]))
         (-> d (show-item item #t) open-item))]
    [(play) (toggle d)]
    [(previous)
     (if (and (> (deck-position d) 3) (eq? (deck-status d) 'playing))
         (act d '(seek 0))
         (-> d (sequence-step -1) open-item))]
    [(next) (-> d (sequence-step 1) open-item)]
    [(filter tab) (deck-update d [filter tab])]
    [(menu panel) (deck-update d [panel panel] [message #f])]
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
    [(gain value) (-> d (deck-update [gain value] [muted #f]) volume)]
    [(seek target)
     (let ([n (min (max target 0) (deck-duration d))])
       (p:seek! n)
       (deck-update d [position n] [status (if (eq? 'ended (deck-status d)) 'paused (deck-status d))]))]
    [else d])

  ;; Poll the decoder only while preparing or playing. A paused seek gets a
  ;; final redraw once the frame server has had time to deliver the new frame.
  (defn active? [d] (memq (deck-status d) '(playing loading)))
  (defn watch [d next]
    (cond [(and (active? next) (not (active? d)))
           (m:with-effects next (m:every 'clock (/ 1.0 30)))]
          [(and (active? d) (not (active? next)))
           (m:with-effects next (m:cancel 'clock) (m:after 'settle .22))]
          [else next]))

  (defn import-files [d paths replace?]
    (let* ([state (deck-update d [items (if replace? '() (deck-items d))]
                               [panel #f] [picker #f] [message #f])]
           [next (open-item (add-sources state paths))])
      (m:with-effects next
        (m:cancel 'picker)
        (if (active? next) (m:every 'clock (/ 1.0 30)) (m:cancel 'clock))
        (a:perform (cons 'covers paths)
          (fn [report cancelled?]
            (let loop ([ps paths] [out '()])
              (if (or (null? ps) (cancelled?)) out
                  (let* ([file (car ps)] [thumb (p:cover-art file 120)]
                         [next (cons (cons file thumb) out)])
                    ;; Progress events can coalesce. Include the thumbnails
                    ;; already decoded for this selection in each update.
                    (when (zero? (mod (length out) 8)) (report next))
                    (loop (cdr ps) next))))))
        (a:perform (cons 'names paths)
          (fn [report cancelled?]
            (map (fn [path] (cons path (and (not (cancelled?)) (p:display-name path))))
                 paths)) 8))))

  (defn picked [d paths]
    (let* ([mode (deck-picker d)] [next (deck-update d [picker #f])])
      (cond
        [(not paths) d]
        [(null? paths) (m:with-effects next (m:cancel 'picker))]
        [(eq? mode 'subtitle)
         (m:with-effects (deck-update next [message "Loading subtitle…"]) (m:cancel 'picker)
           (a:perform 'captions
             (fn [report cancelled?]
               (or (local-subtitle root (car paths)) "Unsupported subtitle file")) 20))]
        [(eq? mode 'save)
         (let ([files (->> d local-music (map Track-source))])
           (m:with-effects (deck-update next [message "Saving playlist…"]) (m:cancel 'picker)
             (a:perform 'save-music
               (fn [report cancelled?] (save-music (car paths) files)) 30)))]
        [(or (eq? mode 'playlist)
             (and (null? (cdr paths)) (member (extension (car paths)) '("m3u" "m3u8"))))
         (m:with-effects (deck-update next [panel 'playlists] [message "Opening playlist…"])
           (m:cancel 'picker)
           (a:perform 'load-music (fn [report cancelled?] (load-music (car paths) cancelled?)) 45))]
        [else (import-files next paths #f)])))

  (defn using-keys? [d]
    (and (deck-full d) (not (deck-panel d)) (not (deck-picker d))
         (memq (deck-status d) '(playing paused ended)) #t))

  (defn handle-player-key [d]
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
      [(next) (watch d (open-item (sequence-step d 1)))]
      [(previous) (watch d (open-item (sequence-step d -1)))]
      [(first) (watch d (open-item (show-item d (car (deck-items d)) #t)))]
      [(last) (watch d (open-item (show-item d (car (last-pair (deck-items d))) #t)))]
      [else d]))

  (defevent step [d event]
    [(start)
     (ui:system-bars! #f #f)
     (c:window-size! 1040 762)
     (let ([s (restore d)])
       (if-let [item (current s)]
         (as-> s state (show-item state item #f) (open-item state) (watch d state))
         s))]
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
           (watch d next)))])

  (defn update "Keep decoder, panel and keyboard effects in sync with the next deck." [d event]
    (m:extend-effects
      [next (if (memq (car event) '(tracks select-track online search download language paste-key forget-key))
                (track-action root d event)
                (step d event))]
      (let* ([leaving (and (deck-panel d) (not (deck-panel next)))]
             [path (deck-id next)]
             [changed? (not (equal? path (deck-id d)))]
             [keys? (using-keys? next)]
             [keys-changed? (not (eq? keys? (using-keys? d)))]
             [ready? (and (eq? (deck-status d) 'loading)
                          (memq (deck-status next) '(paused playing))
                          (deck-playing-video next) (not (Track-bundled? (current next))))])
        (m:effects (if leaving (deck-update next [outgoing (deck-panel d)]) next)
          [leaving (m:after 'retire-panel panel-duration)]
          [(and leaving (eq? (deck-panel d) 'playlists)) (a:cancel 'load-music)]
          [keys-changed?
           (fn [send!] (v:player-keys! keys?))]
          [keys-changed?
           (if keys? (m:every 'player-keys .035) (m:cancel 'player-keys))]
          [ready? (discover-action root next)]
          [(and (not ready?) (or changed? (eq? (deck-status next) 'loading)))
           (a:cancel 'captions)]
          [(and (deck-full next) (deck-chrome next)
                (or (not (deck-full d)) leaving (memq (car event) '(play seek speed expand))))
           (m:after 'hide 3.2)]
          ;; Only a newly selected local track needs a large texture.
          [changed?
           (a:perform-when (and path (not (Track-bundled? (current next)))) ['sleeve 12] (report cancelled?)
             (if-let [cover (p:cover-art path 640)]
               (and (not (cancelled?)) (list path cover (p:cover-art path 18)))
               #f))]))))

  (defn run-mona [initial]
    (suppress-greeting #t)
    (ui:run-viewport initial update view)))
