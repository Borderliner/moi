;; Never write to the user's real Open With or RegisteredApplications keys.
(windows-only)
(vs!)
(put "moi-title.h" (cat "#define MOI_TITLE \"Registration fixture\"\n"
  (file-header (obj '("text/plain" . #("moitest"))) "org.moi.probe.handlers")))
(let ([lib (path sdl "lib/x64")])
  (copy (path lib "SDL3.dll") (tmp "SDL3.dll"))
  (ok "cl.exe" "/nologo" "/std:c11" (cat "/I" temp)
      (cat "/I" (path root "platforms/windows/native")) (cat "/I" (path sdl "include"))
      (cat "/Fo" (tmp "test.obj")) (cat "/Fe" (tmp "handlers.exe"))
      (path root "tests/windows-handlers.c") (path lib "SDL3.lib") "advapi32.lib")
  (has (ok (tmp "handlers.exe")) "register=0" "cleaned=0"))
