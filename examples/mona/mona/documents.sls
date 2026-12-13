(library (mona documents)
  (export load-music save-music)
  (import (chezscheme) (moi syntax) (prefix (moi cinema) v:) (prefix (moi playback) p:) (mona playlist))

  (defn load-music [path cancelled?]
    (defn resolve [file]
      (and (not (cancelled?))
           (if (content? file)
               (and (not (eq? (machine-type) 'ta6nt)) (p:display-name file) file)
               (v:relative-document path file))))
    (if-let [bytes (v:read-document path)]
      (read-m3u bytes resolve)
      #f))

  (defn save-music [path files]
    (let* ([dir (path-parent path)]
           [names (map (fn [file]
                         (if (and (not (content? file)) (string-ci=? dir (path-parent file)))
                             (let ([name (path-last file)])
                               (if (local-path? name) name file))
                             file))
                       files)])
      (for-each (fn [file] (when (content? file) (v:retain-document! file))) files)
      (and (not (exists (fn [file] (string-ci=? file path)) files))
           (v:write-document! path (write-m3u names))))))
