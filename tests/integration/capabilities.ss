;; Rebuild the same release with and without optional services. Check both
;; the executable itself and the public API from within the compiled app.
(load "tests/device.ss")
(define platform-name (or requested (if serial abi host)))
(define mobile? (member platform-name '("x86_64" "arm64-v8a")))
(define os (if mobile? "android" host))
(define id (test-id "capabilities"))
(define app (tmp "Capabilities"))
(define (source optional?)
  (format "(import
  moi
  moi/system
  moi/container~a)

(assert (eq? (system/platform) '~a))
(assert (system/supports? 'files))
(assert (system/supports? 'windows))
(assert (system/supports? 'displays))
(assert (eq? (system/supports? 'multiple-windows) (not (eq? (system/platform) 'android))))
(assert (system/supports? 'file-dialogs))
(assert (system/supports? 'documents))
(assert (eq? (system/supports? 'persisted-grants) (eq? (system/platform) 'android)))
(assert (not (system/supports? 'http)))
(assert (not (system/supports? 'cover-art)))
(assert (eq? (system/capability-status 'http 'macos) 'unimplemented))
(assert (eq? (system/capability-status 'database) 'supported))
(assert (eq? (system/supports? 'haptics) ~s))
(assert (eq? (system/supports? 'gamepad) ~s))
(assert (eq? (system/supports? 'database) ~s))
(assert (= (length (system/linked-modules)) ~a))
(moi/log-line \"PASS native capabilities ~a ~s\")
(container/run 0 (fn [model event] model) (fn [model] (container/label :title \"Probe\")))
" (if optional? "\n  moi/gamepad\n  moi/database" "") os
  (and (or mobile? mac?) #t) optional? optional? (if optional? 2 0) os optional?))

(define (inspect data optional?)
  (let ([s (utf8->string data)])
    (ensure (find-at s "moi_system_info") "Missing capability binding")
    (for-each (lambda (name)
      (ensure (eq? (and (find-at s name) #t) optional?) "Incorrect linkage of ~a" name))
      '("moi_db_open" "moi_pad_count"))
    (for-each (lambda (name) (ensure (not (find-at s name)) "Unexpected linkage of ~a" name))
      '("moi_camera_count" "moi_net_create" "moi_player_call"))))

(define (desktop-probe package optional?)
  (let* ([dir (tmp (if optional? "services" "core"))]
         [binary (path dir (cond [windows? "Probe.exe"] [mac? "Probe.app/Contents/MacOS/Probe"] [else "Probe"]))])
    (mkdirs dir)
    (cond [windows? (unzip package dir)]
          [mac? (ok "ditto" "-x" "-k" package dir)]
          [else (ok "tar" "-xzf" package "-C" dir)])
    (inspect (bytes binary) optional?)
    (if windows?
        (smoke dir binary)
        (has (in-dir dir (lambda () (ok "env" "MOI_RENDERER=software" binary "--smoke")))
             (format "PASS native capabilities ~a ~s" os optional?)))
    (must-exist (path dir "frame-2.png"))))

(define (android-probe package optional?)
  (inspect (entry-bytes package (cat "lib/" abi "/libmain.so")) optional?)
  (when serial
    (with-apk id package (lambda ()
      (let ([pid (launch id)])
        (await-log (lambda () (app-log pid))
          (format "PASS native capabilities android ~s" optional?) "moi: first frame"))))))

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
            '("executable" . "Probe") '("version" . "0.1.0") '("versionCode" . 1)))
(for-each (lambda (optional?)
  (save (path app "main.moi") (source optional?))
  ((if mobile? android-probe desktop-probe)
   (built (moi "build" app "--release" "--target" platform-name)) optional?))
  '(#t #f))
