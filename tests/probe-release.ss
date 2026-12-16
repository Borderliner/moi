;; Reusable project, temporary Android key and packaged release smoke check.
(load "tests/device.ss")
(define platform-name (or requested (if serial abi host)))
(define mobile? (member platform-name '("x86_64" "arm64-v8a")))
(define id (test-id "probe"))
(define app (tmp "Probe"))
(define (desktop-probe package inspect message)
  (let* ([dir (tmp (fresh))]
         [binary (path dir (cond [windows? "Probe.exe"] [mac? "Probe.app/Contents/MacOS/Probe"] [else "Probe"]))])
    (mkdirs dir)
    (cond [windows? (unzip package dir)]
          [mac? (ok "ditto" "-x" "-k" package dir)]
          [else (ok "tar" "-xzf" package "-C" dir)])
    (inspect (bytes binary))
    (if windows?
        (has (smoke dir binary) message)
        (has (in-dir dir (lambda () (ok "env" "MOI_RENDERER=software" binary "--smoke")))
             message))
    (must-exist (path dir "frame-2.png"))))

(define (android-probe package inspect message)
  (inspect (entry-bytes package (cat "lib/" abi "/libmain.so")))
  (when serial
    (with-apk id package (lambda ()
      (let ([pid (launch id)])
        (await-log (lambda () (app-log pid))
          message "moi: first frame"))))))

(ensure (or mobile? (equal? platform-name host)) "Choose the current desktop host or an Android ABI")
(when serial
  (ensure mobile? "Use --serial with an Android ABI")
  (check-avd)
  (putenv "MOI_KEYSTORE" (tmp "test.p12"))
  (putenv "MOI_KEY_ALIAS" "test")
  (putenv "MOI_STORE_PASSWORD" (fresh))
  (ok (exe (path jdk "bin/keytool")) "-genkeypair" "-keyalg" "RSA" "-keysize" "2048"
      "-dname" "CN=Temporary" "-validity" "2" "-alias" "test" "-keystore" (tmp "test.p12")
      "-storepass:env" "MOI_STORE_PASSWORD"))

(write-json (path app "moi.json") (obj (cons "id" id) '("name" . "Probe")
            (cons "renderer" (if serial "gpu" "default"))
            '("executable" . "Probe") '("version" . "0.1.0") '("versionCode" . 1)))
(define (probe-release package inspect message)
  ((if mobile? android-probe desktop-probe) package inspect message))
