;; Run the SDK from outside the checkout, including a project with its own docs.
(put "docs/language.md" "Local file")
(put ".moi-version" (sdk-version root))
(in-dir temp
  (lambda ()
    (has (moi "help") "moi docs [topic]")
    (has (moi "docs") (sdk-version root) root "index  moi documentation"
         "language  The moi application language" "ui  Declarative UI")
    (for-each (lambda (pair)
                (same (moi "docs" (car pair)) (replace (text (path root "docs" (cdr pair))) "\r" "")))
              '(("index" . "README.md") ("language" . "language.md") ("UI" . "ui.md")))
    (bad "moi docs" "docs" "../README")
    (bad "Unknown guide" "docs" "missing")
    (bad "without options" "docs" "ui" "--target" "windows")
    (put ".moi-version" "invalid")
    (bad "stable SDK version" "docs" "language")))
