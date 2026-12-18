(load "tests/probe-release.ss")
(copy "tests/core-scaling.ss" (path app "main.ss"))
(define package (built (moi "build" app "--release" "--target" platform-name)))
(define marker "PASS controlled release frame")
(define (check-log log)
  (for-each (lambda (line) (when (find-at line "core timing") (display line) (newline)))
            (split log "\n"))
  (has log "core timing computed" "core timing stack" marker)
  (lacks log "Unhandled Scheme error" "FATAL EXCEPTION"))
(cond
  [mobile?
   (lacks (aapt "badging" package) "application-debuggable")
   (when serial
     (with-apk id package
       (lambda ()
         (let* ([pid (launch id)] [log (lambda () (app-log pid))])
           (await-log log "moi: first frame")
           (eventually 10000 "probe input focus"
             (lambda ()
               (exists (lambda (line) (and (find-at line "mCurrentFocus=") (find-at line id)))
                       (split (shell "dumpsys" "window" "displays") "\n"))))
           (input! "tap" 350 560)
           (check-log (await-log log marker))))))]
  [else
   (windows-only)
   (unzip package (tmp "unpacked"))
   (check-log (smoke app (tmp "unpacked/Probe.exe")))
   (must-exist (path app "frame-2.png"))])
