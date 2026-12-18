(library (moi build)
  (export flavor setting app-version sdk-version)
  (import (chezscheme) (prefix (moi json) json:))

  ;; Capture public configuration at expansion, before packaging app.boot.
  ;; Reading the environment at application startup would lose the selection.
  (define-syntax settings
    (lambda (stx)
      (let ([value (getenv "MOI_BUILD_SETTINGS")])
        (datum->syntax #'settings (if (and value (positive? (string-length value))) value "{}")))))
  (define descriptor (json:parse settings))
  (define (app-version) (json:ref descriptor "appVersion" #f))
  (define (sdk-version) (json:ref descriptor "sdkVersion" #f))
  (define (flavor) (json:ref descriptor "flavor" #f))
  (define (setting name)
    (unless (string? name) (error 'setting "expected a public setting name" name))
    (json:ref (json:ref descriptor "values" (json:object)) name #f)))
