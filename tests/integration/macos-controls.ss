(ensure mac? "Run this suite on macOS")
(define controls (tmp "controls"))
(ok "cmake" "-S" "tests/macos" "-B" controls "-G" "Ninja"
    (cat "-DHOST=" (path chez machine-name)) (cat "-DMACHINE=" machine-name)
    (cat "-DSDL3_DIR=" (path sdk (platform host) "SDL3-3.4.22/lib/cmake/SDL3")))
(ok "cmake" "--build" controls)
(parameterize ([limit-ms 60000]) (ok (path controls "controls")))
