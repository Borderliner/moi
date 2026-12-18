;; Only known, generated paths below the SDK are eligible. Validate the entire
;; deletion plan first, including reparse points and protected files.
(define (with-lock exclusive? optional? proc)
  (let ([p (under root "build/.moi.lock")])
    (mkdirs build)
    (let ([fd ((foreign-procedure "cli_lock" (utf-8 int) iptr) p (if exclusive? 1 0))])
      (if (< fd 0)
          (unless optional? (fail "Cannot lock ~a. Wait for active builds and cleanup to finish." p))
          (dynamic-wind void proc (lambda () ((foreign-procedure "cli_unlock" (iptr) void) fd)))))))
;; Independent writers share the cleanup lease. Serialize only mutable
;; destinations and the short-lived compiler/cache stage for each profile.
(define (with-writer key proc)
  (let* ([file (under build (path "locks" (cat (hash-strings (list (string-downcase key))) ".lock")))]
         [lock (foreign-procedure "cli_lock" (utf-8 int) iptr)]
         [unlock (foreign-procedure "cli_unlock" (iptr) void)])
    (mkdirs (parent file))
    (let retry ([deadline (+ (real-time) 180000)])
      (let ([fd (lock file 1)])
        (cond [(>= fd 0) (dynamic-wind void proc (lambda () (unlock fd)))]
              [(>= (real-time) deadline) (fail "Build destination is busy: ~a" key)]
              [else (sleep (make-time 'time-duration 50000000 0)) (retry deadline)])))))
(define (build-dirs)
  (let ([scratch-dir (under root "build/scratch")])
    (append
      (flat-map (lambda (t)
        (flat-map (lambda (prefix)
          (let ([name (cat prefix t)])
            (cons (path "build" name) (opt (option 'cache) (path "build/cache" name)))))
          '("" "release-" "dev-"))) (if requested (list requested) (cons "host" targets)))
      (if requested
          (flat-map (lambda (id)
            (if (hex? id 20)
                (map (lambda (prefix) (path "build/variants" id (cat prefix requested))) '("" "release-" "dev-"))
                '())) (names (under root "build/variants")))
          (append '("build/variants") (opt (option 'cache) "build/cache/variants")
            '("platforms/android/app/build" "platforms/android/app/.cxx" "platforms/android/build"
                    "android/app/build" "android/app/.cxx" "android/build")
            (map (lambda (n) (path "build/scratch" n))
                 (filter (lambda (n) (and (hex? n 32) (string=? (string-downcase n) n))) (names scratch-dir))))))))
(define (clean)
  (define total 0)
  (define count 0)
  (define dry? (option 'dry-run))
  (define (go)
    (let ([plan (filter (lambda (s) (dir? (under root s))) (build-dirs))])
      (for-each (lambda (rel)
        (let* ([d (under root rel)]
               [files (walk d (lambda (r n)
                 (let ([s (string-downcase n)])
                   (ensure (not (or (member s '(".git" ".env")) (starts? s ".env.")
                                    (member (ext s) '("jks" "keystore" "p12" "pfx" "pem" "key"))))
                           "Protected file in build output at ~a" (path d r))) #t))]
               [sum (fold-left (lambda (a f) (+ a (size (path d f)))) 0 files)])
          (set! total (+ total sum))
          (set! count (+ count (length files)))
          (printf "~10,2f MiB  ~a\n" (/ sum 1048576.0) rel))) plan)
      (unless dry? (for-each (lambda (r) (remove-tree (under root r))) plan))
      (printf "~a ~a files (~,2f MiB, ~a bytes)\n" (if dry? "Would remove" "Removed") count (/ total 1048576.0) total)))
  (if dry? (go) (with-lock #t #f go)))
(define (prune! profile)
  (with-lock #t #t
    (lambda ()
      (let* ([dir (under root (path "build/cache" profile "programs"))]
             [entries (filter (lambda (n) (and (hex? n 64) (equal? n (string-upcase n))
                                               (dir? (under dir n)))) (names dir))])
        (when (> (length entries) 16)
          (for-each (lambda (n)
            (let* ([d (under dir n)] [ls (names d)])
              (when (and (member "hashes" ls)
                         (for-all (lambda (s) (and (member s '("hashes" "0" "1" "2")) (file? (under d s)))) ls))
                (remove-tree d))))
            (list-tail (list-sort (lambda (a b) (time>? (file-modification-time (path dir a))
                                                        (file-modification-time (path dir b)))) entries) 16)))))))
