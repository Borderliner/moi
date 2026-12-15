;; Keep the native build directory and vary only the Scheme imports.
(define platform-name (or requested "windows"))
(define desktop (equal? platform-name "windows"))
(define app (tmp "Devices"))
(write-json (path app "moi.json") (obj '("id" . "org.moi.probe.devices") '("name" . "Devices")
        '("executable" . "Devices") '("version" . "0.1.0") '("versionCode" . 1)))
(for-each (lambda (module)
  (save (path app "main.moi")
    (format "(import moi/container ~a)\n(container/run 0 (fn [model event] model) (fn [model] (container/label :title \"Probe\")))"
            (if module (cat "moi/" module) "")))
  (let* ([file (built (moi "build" app "--target" platform-name "--release"))]
         [entry (if desktop "Devices.exe" (cat "lib/" platform-name "/libmain.so"))]
         [symbols (utf8->string (entry-bytes file entry))])
    (has symbols "moi_clipboard_read")
    ((if (equal? module "camera") has lacks) symbols "moi_camera_count")
    ((if (equal? module "gamepad") has lacks) symbols "moi_pad_count")
    (unless desktop ((if (equal? module "camera") has lacks) (aapt "permissions" file) "android.permission.CAMERA"))))
  '("camera" "gamepad" #f))
