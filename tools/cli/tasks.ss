;; Repository tasks are explicit so project files can never register commands.
(define (invoke . args) (apply run scheme "--script" (path root "tools/moi.ss") args))
(case (and input (string->symbol input))
  [(test-plugin test-provider test-network test-tar) (load "tests/desktop-probes.ss")]
  [(package-examples release-guide package-demo package-sdk package-editors release-package) (load "tools/cli/distribute.ss")]
  [(verify-apks verify-demo) (load "tests/distribution.ss")]
  [(build-speed) (load "tests/build-speed.ss")]
  [(unicode) (load "tools/cli/unicode.ss")]
  [(test-cli) (run scheme "--libdirs" "scheme" "--script" "tests/toolchain.ss")]
  [else (fail "Unknown SDK task ~a" input)])
