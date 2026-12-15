;; Resolve the SDK from this script, independent of the caller's directory.
(import (chezscheme))
(define caller (current-directory))
(current-directory (path-parent (path-parent (car (command-line)))))
(library-directories '("scheme"))
(load "tools/cli/main.ss")
