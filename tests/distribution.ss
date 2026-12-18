;; Inspect the actual archives, independently of the most recent build.
(define dist (if (option 'source) (absolute (option 'source)) build))
(define demo? (equal? input "verify-demo"))
(define (entry data index name)
  (let ([item (assoc name index)])
    (ensure item "Missing ~a" name)
    (let ([b (zip-read data item (* 128 mib))])
      (ensure (> (bytevector-length b) 0) "Empty ~a" name) b)))
(define (check-elf data abi file)
  (define (u64 at) (bytevector-u64-ref data at (endianness little)))
  (define loads 0)
  (ensure (>= (bytevector-length data) 64) "Truncated ELF in ~a" file)
  (machine! data (cat "android-" abi))
  (let ([off (u64 32)] [step (u16 data 54)] [count (u16 data 56)])
    (ensure (and (>= step 56) (<= (+ off (* count step)) (bytevector-length data)))
            "Invalid program headers in ~a" file)
    (do ([i 0 (+ i 1)] [at off (+ at step)]) ((= i count))
      (when (= (u32 data at) 1)
        (ensure (and (>= (u64 (+ at 48)) 16384)
                     (= (mod (u64 (+ at 8)) 16384) (mod (u64 (+ at 16)) 16384)))
                "LOAD segment in ~a does not support 16 KiB pages" file)
        (set! loads (+ loads 1)))))
  (ensure (> loads 0) "No LOAD segments in ~a" file)
  (printf "16 KiB aligned ~a\n" file))
(define (check-apk file data index abi)
  (define prefix (cat "lib/" abi "/"))
  (define aapt (exe (path tools "aapt2")))
  (apk-sign "verify" file)
  (run (exe (path tools "zipalign")) "-c" "-P" "16" "4" file)
  (let ([permissions (replace (capture aapt "dump" "permissions" file) "\r" "")])
    (ensure (and (member "package: org.moi.scheme" (split permissions "\n"))
                 (not (exists (lambda (k) (find-at permissions k))
                   '("ACTIVITY_RECOGNITION" "android.permission.CAMERA" "android.permission.INTERNET"))))
            "Unexpected demo package or permissions in ~a" file))
  (when demo?
    (let* ([line (find (lambda (s) (starts? (trim s) "versionCode ")) (lines "platforms/android/app/build.gradle"))]
           [code (cadr (split (trim line) " "))]
           [metadata (capture aapt "dump" "badging" file)])
      (ensure (and (not (find-at metadata "application-debuggable"))
                   (starts? metadata (format "package: name='org.moi.scheme' versionCode='~a' versionName='~a'" code (sdk-version root))))
              "Incorrect release metadata in ~a" file)))
  (for-each (lambda (n) (ensure (assoc (cat prefix n) index) "Missing ~a" n)) '("libmain.so" "libSDL3.so"))
  (for-each (lambda (n)
    (when (ends? n ".so")
      (ensure (starts? n prefix) "Unexpected ABI in ~a" n)
      (check-elf (entry data index n) abi n))) (map car index)))

(define probes
  '("MOI_LIVE_DIR"
    "initial.so"
    "moi-live"
    "unable to locate expanded library file"
    "No mounted UI tree."
    "Pick a control"
    "Picked #~a"
    "expected a string, symbol or integer key"
    "Preview requires a mounted UI tree."
    "Motion speed updated."
    "No matching mounted animation."
    "update_us"
    "dispatch!"
    "ui-graph"
    "process_peak_kib"
    "Reactive dependencies (cumulative build time)"))
(define (contains-bytes? data marker)
  (let* ([m (string->utf8 marker)] [n (bytevector-length m)] [end (- (bytevector-length data) n)])
    (let loop ([i 0])
      (and (<= i end)
           (or (let match ([j 0]) (or (= j n) (and (= (bytevector-u8-ref data (+ i j)) (bytevector-u8-ref m j))
                                                     (match (+ j 1)))))
               (loop (+ i 1)))))))
(define (isolated? d data index abi desktop prefix)
  (define machine (if desktop machine-name (if (equal? abi "x86_64") "ta6le" "tarm64le")))
  (define patch (if (equal? machine machine-name) "host" (path chez (cat "xc-" machine) "s/xpatch")))
  (define boot (if desktop (path chez machine "boot" machine) (path chez "boot" machine)))
  (define native (entry data index (if desktop "moi.exe" (cat "lib/" abi "/libmain.so"))))
  (define controls (if desktop '("dev" "native-dev") '("dev")))
  (define files (map car index))
  (ensure (equal? (entry data index (cat prefix "content/moi.png")) (bytes "assets/moi.png")) "Wrong mascot artwork")
  (ensure (= 2 (length (filter (lambda (n) (ends? n ".boot")) files))) "Unexpected boot images")
  (for-each (lambda (file)
    (let ([n (string-downcase (leaf file))])
      (ensure (not (or (member n '("moi-live" "update.so" "initial.so")) (member (ext n) '("ss" "sls" "wpo"))
                       (exists (lambda (s) (starts? n s)) '("libmpv" "libavcodec" "libavformat" "libavfilter"
                                                            "libswscale" "libavutil" "libswresample"))))
              "Unexpected development file or codec ~a" n))) files)
  (for-each (lambda (s) (ensure (not (contains-bytes? native s)) "Unexpected service ~a in ~a" s abi))
    '("moi_camera_count" "moi_camera_preview" "moi_pad_count" "moi_pad_open" "moi_camera_test_frame"
      "moi_test_attach" "moi_profile" "moi_trace" "bench_clock" "bench_emit" "moi_db_open" "moi_net_create" "moi_player_call"))
  ;; A fresh development boot is the positive control for each probe.
  (mkdirs (path d "core"))
  (run scheme "--script" "tools/live/compile.ss" patch (path d "core") "host" d (path d "dev.boot") (path boot "scheme.boot"))
  (for-each (lambda (n)
    (when (and (ends? n ".sls") (not (member "private" (split n "/"))))
      (ensure (file? (path d "core" (cat (stem n) ".so"))) "Missing ~a in the ~a development host" n abi))) (walk "scheme"))
  (apply run scheme "--script" "tests/release-isolation.ss" (path d "dev.boot")
         (append (opt desktop (path d "native-dev.boot") "--native") (list (path d "app.boot") (path d "petite.boot"))))
  (for-each (lambda (name)
    (let ([raw (bytes (path d (cat name ".boot.raw")))])
      (for-each (lambda (marker)
        (ensure (eq? (not (contains-bytes? raw marker)) (not (member name controls)))
                "Unexpected presence or absence of ~a in ~a ~a" marker abi name)) probes)))
    (append controls '("app" "petite"))))
(define (verify-release abi)
  (define desktop (equal? abi "windows"))
  (define file (path dist (if desktop "moi-windows-x64.zip"
                             (cat (if (option 'legacy) "moi-legacy-" "moi-") abi ".apk"))))
  (define data (bytes file))
  (define index (zip-index data))
  (define prefix (if desktop "" "assets/"))
  (unless desktop (check-apk file data index abi))
  (scratch (under root "build/scratch") (lambda (d)
    (for-each (lambda (name) (save (path d name) (entry data index (cat prefix name)))) '("app.boot" "petite.boot"))
    (when demo? (isolated? d data index abi desktop prefix))))
  (printf "PASS ~a ~a bytes ~a\n" (leaf file) (bytevector-length data) (digest data)))
(with-lock #f #f (lambda ()
  (when (and demo? windows?) (verify-release "windows"))
  (for-each verify-release '("arm64-v8a" "x86_64"))))
