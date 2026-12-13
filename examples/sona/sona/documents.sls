(library (sona documents)
  (export load-music save-music)
  (import (chezscheme) (prefix (moi cinema) v:) (prefix (moi playback) p:) (sona playlist))

  (define (load-music path cancelled?)
    (let ([bytes (v:read-document path)])
      (and bytes
        (read-m3u bytes
          (lambda (file)
            (and (not (cancelled?))
                 (cond [(content? file)
                        (and (not (eq? (machine-type) 'ta6nt)) (p:display-name file) file)]
                       [else (v:relative-document path file)])))))))

  (define (save-music path files)
    (let* ([dir (path-parent path)]
           [names (map (lambda (file)
                         (if (and (not (content? file)) (string-ci=? dir (path-parent file)))
                             (let ([name (path-last file)])
                               (if (local-path? name) name file))
                             file))
                       files)])
      (for-each (lambda (file) (when (content? file) (v:retain-document! file))) files)
      (and (not (exists (lambda (file) (string-ci=? file path)) files))
           (v:write-document! path (write-m3u names))))))
