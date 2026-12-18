;; One process handles one command. Keep per-build state out of the parent
;; shell and out of the children used for compilation and dependency checks.
(define project #f)
(define config (obj '("id" . "org.moi.scheme") '("name" . "moi")))
(define (cfg k . defaults) (apply ref config k defaults))
(define source #f)
(define libs #f)
(define output-name (cat (cond [development? "dev-"] [release? "release-"] [else ""]) target))
(define cache-profile output-name)
(define (release-key id) (take (hash-strings (list "release" (string-downcase id))) 20))
(define (release-work base platform id)
  (path base "variants" (release-key id) (cat "release-" platform)))
(define work (path build output-name))
(define native (path work "native"))
(define assets (path work (if (eq? action 'prepare) "prebuild" "assets")))
(define resources (path work "resources"))
(define plugins (path work "plugins"))
(define modules '())
(define release-dir #f)
(define version #f)
(define variant #f)
(define (select-distribution!)
  (ensure project "Pass a project directory with --flavor.")
  (set! config (flavored-config project config flavor
                 (if (memq action '(check test deps)) requested target)
                 (if release? "release" "debug")))
  (select-work! (take (hash-strings (list project (json:stringify config))) 20)))
(define (select-work! key)
  (set! variant key)
  (set! output-name (path "variants" variant output-name))
  (set! work (under build output-name))
  (set! native (path work "native"))
  (set! assets (path work "assets"))
  (set! resources (path work "resources"))
  (set! plugins (path work "plugins")))
(define (renderer) (choice 'renderer '("gpu" "default" "software") (cfg "renderer" "default")))
(define (project-icon key fallback) (if (cfg key) (absolute (cfg key) project) fallback))
(define (module? name) (member name modules))
(define (selected prefix)
  (sorted (unique (map (lambda (s) (drop s (len prefix)))
                      (filter (lambda (s) (starts? s prefix)) modules)))))
(define (enabled? key) (equal? (env key) "1"))
(define (app-entry src)
  (cond [(not src) (path root "examples/hello.moi")]
        [(not (dir? src)) src]
        [else (let ([main (path src "main.moi")] [other (path src "main.ss")])
          (ensure (not (and (file? main) (file? other))) "Both main.moi and main.ss exist. Pass the intended entry file explicitly.")
          (if (file? main) main other))]))
(define expected-boot #f)
(define (verify-release-boot file)
  (when release?
    (ensure (equal? expected-boot (hash-file file))
            "Program changed after compilation, refusing to publish ~a" file)))
(define (compile-project stage)
  (let* ([check? (eq? action 'check)]
         [args (append (list patch source (path stage "program.so")
                            (path (if check? stage assets) "app.boot"))
                       (opt (not check?) (path boot "petite.boot") (path assets "petite.boot"))
                       (if release? (list "production" target (cfg "id") version
                                         (cat "reports-" (hash-strings (list (cfg "id"))))) '()))])
    (unless check? (mkdirs (safe! assets)))
    (if development? (compile-live stage)
        (with-writer (cat "compiler-" cache-profile)
          (lambda () (compile-cached stage source assets config cache-profile args))))
    (cond [check? (printf "Checked ~a (~a)\n" source target)]
          [(not (eq? action 'prepare))
           (when release? (set! expected-boot (hash-file (path assets "app.boot"))))
           (set! modules (lines (path stage "modules.txt")))
           (copy (path stage "modules.txt") (path work "modules.txt"))
           (stage-plugins!)])))
(define (with-libraries pins proc)
  (if (null? (keys pins)) (proc)
      (scratch (under root "build/packages")
        (lambda (d)
          (set! libs d)
          (expand-libraries project pins d)
          (putenv "MOI_LIBRARY_ROOT" d)
          (putenv "MOI_ASSET_NAMES" (join (names (path d ".assets")) " "))
          (putenv "MOI_NATIVE_NAMES" (join (names (path d ".native")) " "))
          (proc)))))
(define (execute)
  (case action
    [(deps) (ensure project "Pass a project directory to deps.") (unless libs (printf "No dependencies\n"))]
    [(test) (if project (test-project project libs)
                (begin (ensure (not input) "Pass a project directory to test.") (test-framework)))]
    [(prepare)
     (prepare!)
     (when release?
       (ensure (not (or input (option 'host-only))) "Use prepare --release --target TARGET without a project.")
       (set! source (path root "tools/prebuild.ss"))
       (set! version (sdk-version root))
       (scratch work compile-project))
     (printf "Ready ~a\n" boot)]
    [else
     (ensure (file? source) "Missing Scheme entry file ~a" source)
     (unless (eq? action 'check) (install! profile))
     (prepare!)
     (printf "Compiling ~a (~a)\n" source target)
     (if development? (start-live)
         (begin
           (scratch work compile-project)
           (unless (eq? action 'check) (if desktop? (build-desktop) (build-android)))))]))
(define (build-command src)
  (define distributions empty)
  (set! project (cond [(dir? src) src]
                 [(and src (member (leaf src) '("main.moi" "main.ss")) (file? (path (parent src) "moi.json"))) (parent src)]
                 [else #f]))
  (when project (set! config (read-config project)))
  (set! distributions (cfg "flavors" empty))
  (if flavor (select-distribution!) (set! config (without config "flavors")))
  (let* ([settings (with (cfg "distribution" empty) "sdkVersion" (sdk-version root))]
         [settings (if (cfg "version") (with settings "appVersion" (cfg "version")) settings)])
    (putenv "MOI_BUILD_SETTINGS" (json:stringify settings)))
  (set! source (app-entry src))
  (when (and release? (not (eq? action 'prepare)))
    (ensure project "Use a project directory for a release build.")
    (ensure (not (or (enabled? "MOI_RENDER_BENCHMARK") (enabled? "MOI_SERVICE_PROBE"))) "Disable test probes for release builds.")
    (set! version (cfg "version" (if desktop? "0.1.0" (sdk-version root))))
    (unless variant (select-work! (release-key (cfg "id"))))
    (set! release-dir (under root (apply path "build/release" (cfg "id") (opt flavor flavor))))
    (unless desktop? (prepare-signing!))
    (mkdirs release-dir))
  ;; Even unselected signing identities must stay out of child processes.
  (clear-signing! distributions)
  (with-lock #f #f
    (lambda ()
      (under build output-name)
      (let ([pins (cfg "dependencies" empty)])
        (with-libraries
          (if (memq action '(test deps)) pins
              (apply obj (filter (lambda (p) (not (ref (cdr p) "testOnly"))) (json:members pins))))
          (lambda ()
            (cond [(memq action '(test deps check)) (execute)]
                  [else
                   ;; Also serialize two checkouts targeting the same public
                   ;; release name, even if they selected different flavors.
                   (with-writer
                     (cond [(eq? action 'prepare) output-name]
                           [release? (cat "artifact-" target "-" (cfg "id"))]
                           [desktop? output-name]
                           [else "android-development"])
                     execute)]))))))
  (when written? (prune! cache-profile)))
