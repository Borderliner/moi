;; Package authors run their own trusted test project against a fresh ZIP,
;; including its declared dependencies and production import selection.
(ensure (option 'source) "Supply --source path/to/package")
(define checkout (absolute (option 'source)))
(define fixture (path checkout "tests/probe"))
(must-exist (path fixture "main.moi"))
(load "tests/probe-release.ss")
(define archive (built (moi "publish" checkout "--output" temp)))
(define sha (hash-file archive))
(has (text (cat archive ".sha256")) sha)
(printf "Testing ~a ~a\n" (leaf archive) sha)
(copy (path fixture "main.moi") (path app "main.moi"))
(let ([assets (path fixture "assets")])
  (when (file-directory? assets)
    (for-each (lambda (f) (copy (under assets f) (under (path app "assets") f))) (walk assets))))
(moi "add" archive "--project" app "--target" platform-name
     "--registry" (or location (path root "registry/registry-v1.json")))
(define package (built (moi "build" app "--release" "--target" platform-name)))
(when mobile? (lacks (aapt "badging" package) "application-debuggable"))
(with-env "SDL_AUDIO_DRIVER" "dummy"
  (lambda ()
    (probe-release package
      (lambda (binary) (ensure (> (bytevector-length binary) 0) "Empty executable"))
      "PASS package probe")))
