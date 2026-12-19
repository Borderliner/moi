;; Create a package the SDK has never seen. Importing the transformer
;; would throw, so an editor that evaluates packages will fail this test.
(define lib (tmp "author"))
(define metadata (path lib "moi-editor.json"))
(define app (tmp "consumer"))
(put "author/src/third-party.sls"
  "(library (third-party) (export blocks) (import (chezscheme))
    (define-syntax blocks (lambda (x) (error 'blocks \"must not expand in editor\"))))")
(put "author/moi-package.json" "{\"name\":\"third-party\",\"version\":\"1.0.0\"}")
(put "author/LICENSE" "Test fixture")
(put "author/README.md" "Test fixture")
(define guide
  "{\"schema\":1,\"libraries\":{\"third-party\":{\"blocks\":{\"summary\":\"Read ordered fields.\",\"returns\":\"A list.\",\"example\":\"(@ [id 1])\",\"syntax\":{\"layout\":\"rows\",\"minItems\":2,\"unique\":true}}}}}")
(for-each
  (lambda (before after message)
    (save metadata (replace guide before after))
    (bad message "publish" lib "--output" app))
  '("third-party" "rows" "minItems" "true" "schema" "summary" "Read ordered fields.")
  '("../other" "run" "execute" "1" "future" "path" "```")
  '("Missing package library" "Unknown syntax layout" "only the following keys"
    "Expected a boolean" "only the following keys" "only the following keys" "Missing or invalid text"))
(save metadata (make-string 262145 #\x))
(bad "256 KiB" "publish" lib "--output" app)
(save metadata guide)
(moi "publish" lib "--output" app)
(define archive (path app "third-party-1.0.0.zip"))
(define hash (hash-file archive))
(define (pin!)
  (write-json (path app "moi.json")
    (obj '("name" . "Consumer") '("id" . "org.moi.consumer")
         (cons "dependencies" (obj (cons "third-party"
            (obj '("version" . "1.0.0") (cons "source" (leaf archive)) (cons "sha256" hash))))))))
(pin!)
(define main (path app "main.moi"))
(save main "(import third-party:other)\n(other/blocks [id 1] [id 2])\n")
(moi "deps" app)
(expect (text (path root "build/editor-packages" hash "moi-editor.json")) => guide)
(bad "Duplicate row key id" "lint" main "--check")
(save main "(import third-party:other)\n(other/blocks [id 1] [value 2])\n")
(moi "lint" main "--check")
(moi "fmt" main)
(has (replace (text main) "\r" "") "(other/blocks\n  [id 1]\n  [value 2])")
(moi "fmt" main "--check")
;; An archive received from elsewhere gets the same checks as a local publish.
(save archive (make-zip
  (map (lambda (name) (cons name (if (equal? name "moi-editor.json")
                                      (string->utf8 (replace guide "rows" "run"))
                                      (bytes (path lib name)))))
       '("moi-package.json" "src/third-party.sls" "moi-editor.json" "LICENSE" "README.md")) #f))
(set! hash (hash-file archive))
(pin!)
(bad "Unknown syntax layout" "deps" app)

;; The authoring guide is executable. Exercise the exact files a reader
;; would copy, including the JSON and the case where lookup fails.
(let* ([guide (replace (text "docs/extensions.md") "\r" "")]
       [snippet (lambda (kind i)
                  (car (split (list-ref (split guide (cat "```" kind "\n")) i) "\n```")))])
  (put "attempt/moi-package.json" (snippet "json" 1))
  (put "attempt/src/attempt.sls" (snippet "scheme" 2))
  (put "attempt/moi-editor.json" (snippet "json" 2))
  (put "attempt/LICENSE" "Test fixture")
  (put "attempt/README.md" "Test fixture")
  (in-dir temp
    (lambda ()
      (moi "publish" "attempt" "--output" "out")
      (moi "new" "Contact")
      (moi "add" "out/attempt-0.1.0.zip" "--project" "Contact")
      (put "Contact/tests/lookup.moi" (snippet "scheme" 3))
      (moi "fmt" "Contact")
      (moi "lint" "Contact" "--check")
      (has (moi "test" "Contact") "PASS The caller keeps its own result binding"))))
;; Independent clients using the real published syntax, including a rename.
(for-each
  (lambda (name alias)
    (let ([dir (tmp name)])
      (moi "new" dir)
      (moi "add" "moi-forms@0.3.0" "--project" dir)
      (moi "add" "moi-channels@0.1.1" "--project" dir)
      (save (path dir "tests/extension.moi")
        (format "(import (open moi/test) moi-forms:~a moi-channels:jobs)
(test \"field errors are ordered and hygienic\"
  (let* ([tmp \"\"] [errors \"invalid\"] [calls 0]
         [once (fn [x] (set! calls (+ 1 calls)) x)]
         [rule (~a/required errors)]
         [issues (~a/validate-fields [name (once tmp) (once rule)] [age (once tmp) (once rule)])])
    (expect calls => 4)
    (expect issues => (~a/errors (list (list 'name tmp rule) (list 'age tmp rule))))))
(test \"select binds a name only in its receive arm\"
  (let ([q (jobs/create 1)] [value 3])
    (jobs/send! q 42)
    (expect (jobs/select [(receive q value) value] [(timeout 0) value]) => 42)
    (expect value => 3)
    (jobs/close! q)))" alias alias alias alias))
      (moi "test" dir)
      (ok scheme "--libdirs" (cat "tests/mocks" sep "scheme") "--script" "tests/extension-editor.ss" dir)
      (save (path dir "main.moi")
        "(import moi-forms:f)\n(f/validate-fields [title 1 f] [title 2 f])")
      (bad "duplicate field key" "check" dir)))
  '("account" "checkout") '("forms" "validation"))
