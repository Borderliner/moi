(import (chezscheme))
;; Run before application initialization. The GUI subsystem has no console
;; handles, including when the executable is opened from Explorer.
(suppress-greeting #t)
(let ([sink (open-file-output-port "NUL" (file-options no-fail no-truncate)
                                  (buffer-mode block) (native-transcoder))]
      [empty (open-input-string "")])
  (console-input-port empty)
  (current-input-port empty)
  (console-output-port sink)
  (console-error-port sink)
  (current-output-port sink)
  (current-error-port sink))
