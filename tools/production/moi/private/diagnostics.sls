;; Release reports deliberately exclude event values, arbitrary condition
;; messages, irritants and stack data. Only the most recent report is kept.
(library (moi private diagnostics)
  (export report! release-info last-failure clear-failure!)
  (import (chezscheme) (only (moi private native) log-line)
          (moi private build) (prefix (moi files) f:))

  (define file "last-failure.txt")
  (define (last-failure)
    (let ([root (f:open-root namespace)])
      (and (f:exists? root file) (f:read-text root file))))
  (define (clear-failure!)
    (let ([root (f:open-root namespace)])
      (when (f:exists? root file) (f:remove-file! root file))))
  (define (report! phase event condition)
    (let* ([kind (cond [(assertion-violation? condition) 'assertion]
                       [(i/o-error? condition) 'io]
                       [(syntax-violation? condition) 'syntax]
                       [(error? condition) 'error]
                       [else 'condition])]
           [message (format "Unhandled Scheme error: ~a during ~a~%build ~s~%utc ~a"
                      kind phase release-info (time-second (current-time 'time-utc)))])
      (log-line message)
      (guard (e [else (log-line "Cannot save local failure report")])
        (f:write-text! (f:open-root namespace) file message)))))
