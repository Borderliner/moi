;; Observe host timings separately from pass/fail identity regressions.
;; Compare the same CLI host and CPU when checking another revision.
(let ([report (ok scheme "--libdirs" (cat "tests/mocks" sep "scheme")
                  "--script" "tests/identity-bench.ss")])
  (has report "Mixed" "128 explicit" "128 automatic" "mounted 129 nodes")
  (display report))
