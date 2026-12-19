(with-project (app "Reader")
  (define (install name)
    (let* ([v (case (string->symbol name)
                [(moi-markdown) "0.1.0-preview.3"]
                [(moi-charts) "0.1.0-preview.2"]
                [(moi-forms) "0.3.0"]
                [else "0.2.1"])]
           [src (if (option 'source) (path (absolute (option 'source)) (cat name "-" v ".zip")) (cat name "@" v))])
      (apply moi "add" src "--project" app
        (if (option 'registry) (list "--registry" (option 'registry)) '()))))
  (define (verify platform)
    (let* ([log (moi "build" app "--release" "--target" platform)] [file (built log)]
           [items (entries file)]
           [notice (find (lambda (s) (ends? s "NOTICES.txt")) items)])
      (lacks log "Verified moi-test")
      (ensure (not (exists (lambda (s) (ends? s "moi-editor.json")) items))
              "Tooling metadata leaked into an application")
      (expect (length (filter (lambda (s) (and (find-at s "content/packages/moi-icons/") (ends? s ".svg"))) items)) => 32)
      (let ([names (split (replace (utf8->string (entry-bytes file notice)) "\r" "") "\n")])
        (ensure (and (member "moi-icons" names) (not (member "moi-test" names))) "Wrong release notices"))
      (when (equal? platform "windows")
        (unzip file (tmp "run"))
        (smoke (tmp "run") (tmp "run/appreader.exe"))
        (must-exist (tmp "run/frame-2.png")))))
  (copy "tests/ecosystem/main.moi" (path app "main.moi"))
  (copy "tests/ecosystem/check.moi" (path app "tests/check.moi"))
  (for-each install '("moi-forms" "moi-icons" "moi-i18n" "moi-charts" "moi-markdown"))
  (putenv "MOI_REGISTRY" (tmp "no-index.json"))
  (moi "test" app)
  (for-each verify (if requested (list requested) '("windows" "arm64-v8a" "x86_64"))))
