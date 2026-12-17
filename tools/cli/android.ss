;; Start the pinned Java tools directly. Signing values are only restored
;; for the signer and never passed as command arguments.
(define signing #f)
(define java (exe (path jdk "bin/java")))
(define bundle? (equal? package-format "aab"))
(define outputs (path root "platforms/android/app/build/outputs"))
(define (device . args) (append (list adb) (opt (option 'serial) "-s" (option 'serial)) args))
(define (apk-sign . args)
  (apply run java "-jar" (path tools "lib/apksigner.jar") args))
(define (prepare-signing!)
  (let* ([defaults '("MOI_KEYSTORE" "MOI_KEY_ALIAS" "MOI_STORE_PASSWORD" "MOI_KEY_PASSWORD")]
         [names (if (cfg "signing") (map (lambda (s) (cat (cfg "signing") "_" s)) defaults) defaults)]
         [values (map env names)] [store (car values)])
    (for-each (lambda (k) (putenv k "")) (append defaults names))
    (when (or (cfg "signing") (exists (lambda (s) s) values))
      (ensure (and store (cadr values) (caddr values)) "Supply ~a, ~a and ~a together." (car names) (cadr names) (caddr names))
      (ensure (and (file? store) (equal? (absolute store) (slashes store))) "Set MOI_KEYSTORE to the absolute path of your app key store.")
      (set! signing values)))
  (unless (cfg "versionCode")
    (let ([line (find (lambda (s) (starts? (trim s) "versionCode ")) (lines "platforms/android/app/build.gradle"))])
      (set! config (with config "versionCode" (string->number (cadr (split (trim line) " ")))))))
  (set! config (with config "version" version)))
(define (sign! file ext)
  (let ([dest (path work (cat "signed." ext))] [store (car signing)] [alias (cadr signing)]
        [password (caddr signing)] [jarsigner (exe (path jdk "bin/jarsigner"))])
    (with-env "MOI_STORE_PASSWORD" password (lambda ()
      (with-env "MOI_KEY_PASSWORD" (or (cadddr signing) password) (lambda ()
        (if bundle?
            (run jarsigner "-keystore" store "-storepass:env" "MOI_STORE_PASSWORD" "-keypass:env" "MOI_KEY_PASSWORD"
                 "-signedjar" dest file alias)
            (apk-sign "sign" "--ks" store "--ks-key-alias" alias "--ks-pass" "env:MOI_STORE_PASSWORD"
                      "--key-pass" "env:MOI_KEY_PASSWORD" "--v4-signing-enabled" "false" "--out" dest file)))) ))
    (if bundle?
        (begin (run jarsigner "-verify" dest)
          (ensure (exists (lambda (e) (and (starts? (car e) "META-INF/") (member (path-extension (car e)) '("RSA" "DSA" "EC"))))
                          (zip-index (bytes dest))) "No signing certificate in bundle"))
        (apk-sign "verify" "--print-certs" dest))
    dest))
(define (package-android file)
  (let* ([extension (if bundle? "aab" "apk")]
         [label (cat (cfg "id") (flavor-tag) "-" version "-" target (if signing "" "-unsigned"))]
         [dest (path release-dir (cat label "." extension))]
         [artifact (if signing (sign! file extension) file)])
    (unless signing (fprintf (current-error-port) "Unsigned project release. Configure an application signing key before distribution.\n"))
    (unless bundle?
      (run (exe (path tools "zipalign")) "-c" "-P" "16" "4" artifact)
      (let ([info (capture (exe (path tools "aapt2")) "dump" "badging" artifact)])
        (ensure (and (not (find-at info "application-debuggable"))
                     (starts? info (format "package: name='~a' versionCode='~a' versionName='~a'"
                                            (cfg "id") (cfg "versionCode") version))) "Unexpected release APK metadata"))
      (copy (path outputs "native-debug-symbols/release/native-debug-symbols.zip") (path release-dir (cat label "-symbols.zip"))))
    (copy artifact dest)
    (printf "Built ~a\n" dest)))
(define (android-resources!)
  (define manifest (text "platforms/android/app/src/main/AndroidManifest.xml"))
  (define permissions (append (if (module? "session")
                                '("android.permission.FOREGROUND_SERVICE"
                                  "android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"
                                  "android.permission.WAKE_LOCK") '())
                              (opt (module? "notifications") "android.permission.POST_NOTIFICATIONS")
                              (opt (module? "network") "android.permission.INTERNET")
                              (if (file? (path plugins "permissions.txt")) (lines (path plugins "permissions.txt")) '())))
  (when (module? "session")
    (set! manifest (replace manifest "    </application>"
      (cat "        <service android:name=\"org.moi.scheme.MoiMediaService\" android:exported=\"false\"\n"
           "            android:foregroundServiceType=\"mediaPlayback\" android:stopWithTask=\"false\" />\n"
           "    </application>"))))
  (when project
    (safe! resources)
    (when (cfg "androidIcon")
      (copy (project-icon "androidIcon" #f) (under resources "res/mipmap/moi_project.png")))
    (write-json (path resources "app.json")
      (with (apply obj (filter (lambda (p) (member (car p) '("id" "name" "version" "versionCode" "linkScheme" "renderer")))
                               (json:members config))) "customIcon" (and (cfg "androidIcon") #t)))
    (when (cfg "linkScheme")
      (set! manifest (replace manifest "        </activity>"
        (cat "            <intent-filter>\n"
             "                <action android:name=\"android.intent.action.VIEW\" />\n"
             "                <category android:name=\"android.intent.category.DEFAULT\" />\n"
             "                <category android:name=\"android.intent.category.BROWSABLE\" />\n"
             "                <data android:scheme=\"" (cfg "linkScheme") "\" />\n"
             "            </intent-filter>\n        </activity>")))
      (save-changed (path resources "AndroidManifest.xml") manifest)))
  (when (pair? permissions)
    (save-changed (path work "network-manifest.xml")
      (replace manifest "    <application "
        (cat (apply cat (map (lambda (p) (cat "    <uses-permission android:name=\"" p "\" />\n")) (sorted (unique permissions))))
             "    <application " (if (module? "network") "android:networkSecurityConfig=\"@xml/moi_network\" " "")))))
  (pair? permissions))
(define (verify-android file content)
  (let* ([b (bytes file)] [index (zip-index b)] [prefix (if bundle? "base/" "")])
    (when bundle? (ensure (and (assoc "BundleConfig.pb" index) (assoc "base/manifest/AndroidManifest.xml" index))
                          "Invalid Android app bundle"))
    (for-each (lambda (n)
      (let* ([src (path assets n)] [entry (assoc (cat prefix "assets/" n) index)])
        (ensure (and entry (equal? (bytes src) (zip-read b entry (size src)))) "Stale ~a in Android package" n)))
      (append '("app.boot" "petite.boot" "NOTICES.txt") content))
    (for-each (lambda (n)
      (ensure (assoc (cat prefix "lib/" target "/" n) index) "Missing ~a for ~a" n target))
      (append '("libmain.so" "libSDL3.so") (names (path plugins "runtime" target))))))
(define (gradle . args)
  (apply run java "-Xmx64m" "-Xms64m" "-Dorg.gradle.appname=gradle" "-classpath"
         (path sdk "gradle-8.11.1/lib/gradle-gradle-cli-main-8.11.1.jar") "org.gradle.launcher.GradleMain"
         "-p" (path root "platforms/android") args))
(define (build-android)
  (when variant (set! outputs (path work "gradle/outputs")))
  (let* ([content (content! assets)] [permissions? (android-resources!)]
         [task (cond [bundle? ":app:bundleRelease"] [release? ":app:assembleRelease"] [else ":app:assembleDebug"])]
         [file (path outputs (cond [bundle? "bundle/release/app-release.aab"]
                                   [release? "apk/release/app-release-unsigned.apk"] [else "apk/debug/app-debug.apk"]))])
    (apply gradle (cat "-Pabi=" target) (cat "-PmoiRenderer=" (renderer))
           (cat "-PmoiBenchmark=" (on-off? (enabled? "MOI_RENDER_BENCHMARK")))
           (append (opt variant (cat "-PmoiVariant=" (or variant "")))
                   (opt development? "-PmoiLive=true") (opt (enabled? "MOI_SERVICE_PROBE") "-PmoiServiceProbe=ON")
                   (opt project "-PmoiProject=true") (opt (file? (path plugins "permissions.txt")) "-PmoiPlugins=true")
                   (opt permissions? "-PmoiPermissions=true") (opt release? "-PmoiProduction=true")
                   (opt (and release? cache?) "--configuration-cache") (list task "--console=plain")))
    (verify-android file content)
    (if release? (package-android file)
        (let ([out (if development? (path work "dev.apk") (path (if flavor work build) (cat "moi" (flavor-tag) "-" target ".apk")))])
          (apk-sign "verify" file)
          (run (exe (path tools "zipalign")) "-c" "-P" "16" "4" file)
          (copy file out) (printf "Built ~a\n" out)
          (when (eq? action 'run)
            (apply run (device "install" "-r" out))
            (apply run (device "shell" "am" "start" "-W" "-n" (cat (cfg "id") "/org.moi.scheme.MoiActivity"))))))))
