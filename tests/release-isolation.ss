(import (chezscheme))
;; Chez boot images are compressed, including developer-only string literals.
;; Re-encode without compression so the checks cover the contents on each ABI.
(fasl-compressed #f)
(define files (command-line-arguments))
(for-each
  (lambda (path) (strip-fasl-file path (string-append path ".raw") (fasl-strip-options)))
  files)
