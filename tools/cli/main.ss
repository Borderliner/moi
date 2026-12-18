(import (chezscheme) (moi private braces) (prefix (moi json) json:)
        (prefix (moi private capabilities) capabilities:))
(include "tools/cli/modules.ss")
(define (main)
  (validate-options)
  (let ([src (and input (absolute input))])
    (pin! (case action
            [(docs) cwd]
            [(add update remove) (absolute (option 'project cwd))]
            [(fmt lint) (or src cwd)]
            [(check test package build run dev profile migrate deps publish) src]
            [else #f]))
    (configure!)
    (case action
      [(emulator) (load "tools/cli/emulator.ss")]
      [(tools) (load "tools/cli/tasks.ss")]
      [(help) (display (text "tools/cli/help.txt"))]
      [(docs) (load "tools/cli/docs.ss")]
      [(setup) (install! profile) (printf "Ready ~a\n" sdk)]
      [(doctor) (doctor)]
      [(clean) (clean)]
      [(new) (new-project src)]
      [(migrate) (migrate src)]
      [(fmt lint lsp)
       (when (eq? action 'lsp) (putenv "MOI_SESSION_PREFIX" mailbox-prefix))
       (exit (apply status scheme "--libdirs" "scheme" "--script" "tools/editor.ss" (symbol->string action)
                    (if (eq? action 'lsp) '() (list (or src cwd) (if (option 'check) "check" "write")))))]
      [(info search) (show-registry)]
      [(add update remove) (edit-pins (absolute (option 'project cwd)))]
      [(package publish) (if (or (eq? action 'publish) (equal? package-format "library"))
                             (publish src) (build-command src))]
      [(test) (if (option 'suite) (load "tests/integration.ss") (build-command src))]
      [(check prepare deps build run dev) (build-command src)]
      [(restart stop preview inspect repl profile history motion)
       (if development? (build-command src) (inspect-command))]
      [else (fail "Unknown command ~a" action)])))
(guard (e [else (display-condition e (current-error-port)) (newline (current-error-port)) (exit 1)])
  (main))
