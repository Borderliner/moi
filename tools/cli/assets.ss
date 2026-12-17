(define (write-lines file xs) (save file (if (null? xs) "" (cat (join xs "\n") "\n"))))
(define (active-assets)
  (flat-map (lambda (n)
    (package-name! n)
    (map (lambda (r) (path n r)) (array (plugin-spec libs n) "assets"))) (selected "assets:")))
(define (distribution-files folder exclusions)
  (filter (lambda (n) (not (exists (lambda (pattern) (glob? pattern n)) exclusions)))
          (walk folder (lambda (rel n) (not (starts? n "."))))))
(define (asset-files folder)
  (if (and project folder (dir? (under project folder)))
      (distribution-files (under project folder)
        (if (and release? (not desktop?)) (array config "androidReleaseExclude") '())) '()))
(define (write-notices!)
  (define notices
    (map text (list "LICENSE" (path chez "NOTICE") (path chez "LICENSE")
                    (path sdl (if desktop? "LICENSE.txt" "android/LICENSE.txt"))
                    (path chez "lz4/lib/LICENSE") (path chez "zlib/LICENSE") "UNICODE-LICENSE.txt")))
  (define (add! s) (set! notices (append notices (list s))))
  (when libs
    (for-each (lambda (s) (when (ends? s ".LICENSE") (add! (cat (stem s) "\n" (text (path libs s)))))) (names libs)))
  (for-each (lambda (s) (when (find-at s "/notice/") (add! (text (path plugins s))))) (walk plugins))
  (when (exists (lambda (s) (member (string-downcase (ext s)) '("svg" "gif")))
                (append (active-assets) (asset-files "assets") (asset-files (cfg "flavorAssets"))))
    (let ([img (path sdk "SDL3_image-3.4.10")])
      (set! modules (cons "images" modules))
      (write-lines (path work "modules.txt") modules)
      (add! (text (path img "LICENSE.txt")))
      (for-each (lambda (h)
        (let ([s (text (path img "src" h))]) (add! (take s (+ (find-at s "*/") 2))))) '("nanosvg.h" "nanosvgrast.h"))
      (add! (join (filter (lambda (s) (starts? s "/* |")) (lines (path img "src/IMG_gif.c"))) "\n"))))
  (when (module? "database") (add! "SQLite 3.55.0 is in the public domain. https://sqlite.org/copyright.html"))
  (when (and (not desktop?) (module? "network"))
    (for-each add! '("OkHttp and Okio, Square, Inc. https://square.github.io/okhttp/"
                     "Kotlin standard library, JetBrains. https://kotlinlang.org/"
                     "AndroidX, The Android Open Source Project. https://developer.android.com/jetpack/androidx"
                     "Apache License 2.0. See META-INF/androidx/annotation/annotation/LICENSE.txt in this APK.")))
  (save (path assets "NOTICES.txt") (join notices "\n\n")))
(define (glob? pattern s)
  (let loop ([i 0] [j 0] [star #f] [mark 0])
    (let ([c (and (< i (len pattern)) (string-ref pattern i))])
      (cond [(eqv? c #\*) (loop (+ i 1) j (+ i 1) j)]
            [(= j (len s)) (not c)]
            [(or (eqv? c #\?) (eqv? c (string-ref s j))) (loop (+ i 1) (+ j 1) star mark)]
            [star (loop star (+ mark 1) star (+ mark 1))]
            [else #f]))))
(define (shaders! dest)
  (when (and project (dir? (path project "shaders")))
    (let ([src (safe! (path project "shaders"))])
      (for-each (lambda (n)
        (let* ([file (safe! (path src n))]
               [suffix (cond [mac? (and (equal? (ext n) "metal") "metallib")]
                             [(and windows? desktop? (equal? (ext n) "hlsl")) "dxil"]
                             [(equal? (ext n) "frag") "spv"] [else #f])])
          (when (and suffix (file? file))
            (let ([out (under dest (path "shaders" (cat (stem n) "." suffix)))])
              (mkdirs (parent out)) (no-clobber out)
              (cond [(equal? suffix "metallib")
                     (scratch work (lambda (d)
                       (let ([air (path d "shader.air")])
                         (run "xcrun" "-sdk" "macosx" "metal" "-c" file "-o" air)
                         (run "xcrun" "-sdk" "macosx" "metallib" air "-o" out))))]
                    [(equal? suffix "dxil")
                     (run (path (slashes (getenv "WindowsSdkVerBinPath")) "x64/dxc.exe")
                          "-T" "ps_6_0" "-E" "main" "-Qstrip_debug" "-Qstrip_reflect" "-Fo" out file)]
                    [else
                     (unless (equal? target "linux") (install! "shaders"))
                     (run (if (equal? target "linux") "glslc"
                              (exe (path android "ndk/28.2.13676358/shader-tools"
                                      (cat (if mac? "darwin" host) "-x86_64/glslc"))))
                          "-fshader-stage=fragment" "-O" "-o" out file)])
              (ensure (<= (size out) mib) "Compiled shader exceeds 1 MiB")))))
        (names src)))))
(define (content! base)
  (let ([dest (under base "content")])
    (remove-tree dest)
    (for-each (lambda (n) (copy (path project "assets" n) (under dest n))) (asset-files "assets"))
    (when (cfg "flavorAssets")
      (let ([extra (under project (cfg "flavorAssets"))])
        (for-each (lambda (n)
          (asset! n)
          (copy (under extra n) (under dest n)))
          (asset-files (cfg "flavorAssets")))))
    (when (equal? source (path root "examples/hello.moi")) (copy "assets/moi.png" (path dest "moi.png")))
    (for-each (lambda (n) (let ([out (under dest (path "packages" n))])
                (no-clobber out) (copy (path libs ".assets" n) out))) (active-assets))
    (shaders! dest)
    (map (lambda (n) (path "content" n)) (walk dest))))
