;; Repository tasks are explicit so project files can never register commands.
(define (invoke . args) (apply run scheme "--script" (path root "tools/moi.ss") args))
(case (and input (string->symbol input))
  [(test-plugin test-provider test-network test-tar) (load "tests/desktop-probes.ss")]
  [(package-demo package-sdk package-editors release-package) (load "tools/cli/distribute.ss")]
  [(verify-apks verify-demo) (load "tests/distribution.ss")]
  [(build-speed) (load "tests/build-speed.ss")]
  [(unicode) (load "tools/cli/unicode.ss")]
  [(ports)
    (for-each (lambda (item)
      (let* ([name (car item)] [repo (path build name)] [sha (cadr item)])
        (run "git" "clone" "--depth" "1" (cat "https://github.com/moi-meta/" name) repo)
        (ensure (equal? (trim (capture "git" "-C" repo "rev-parse" "HEAD")) sha) "Unexpected revision for ~a" name)
        (invoke "publish" repo "--output" (path sdk "moi-cache"))))
      '(("moi-forms" "484bc1417950b8ec1ebd49d2a9dffd22ce47a4d0")
        ("moi-icons" "f875b0b4f05d8aeaa6f9537cda0daca935d4b29d")
        ("moi-test" "b5217d486bddbb742db47a13829dca47e9a8632a")
        ("moi-i18n" "fbb253b00ed986bc8b29b7f4afa3741f04afe038")
        ("moi-spectrum" "61b0125ab0db7f69237dcc6a30345bc30f893847")
        ("moi-swatches" "24fd62dfeb843ef81983995066605188cdfdd6a5")
        ("moi-playback" "c854e16774c79054ee19360f791c10135a9e7e74")
        ("moi-metadata" "4cf7ee5b190e326d789e5183002f590195c0f637")
        ("moi-mpv" "05642a6c2bb30385fa9a1d9b99053212dc17e69f")))]
  [(test-cli) (run scheme "--libdirs" "scheme" "--script" "tests/toolchain.ss")]
  [else (fail "Unknown SDK task ~a" input)])
