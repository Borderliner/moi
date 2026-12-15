;; Optional x64 AVDs for Windows. Android 30 Google APIs supplies ARM translation.
(define (emulator name api tag port ram disk)
  (define user (path android "moi-user"))
  (define avds (path android "avd"))
  (define avd (path avds (cat name ".avd")))
  (define (init file content) (unless (file? file) (save file content)))
  (ensure windows? "The optional emulator profiles require Windows.")
  (install! name)
  (mkdirs user)
  (mkdirs avd)
  (init (path avds (cat name ".ini")) (format "avd.ini.encoding=UTF-8\npath=~a\ntarget=android-~a\n" avd api))
  (init (path avd "config.ini")
    (format "AvdId=~a
avd.ini.displayname=~a
abi.type=x86_64
hw.cpu.arch=x86_64
hw.cpu.ncore=2
hw.ramSize=~a
hw.lcd.height=1280
hw.lcd.width=720
hw.lcd.density=320
hw.keyboard=yes
hw.accelerometer=yes
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
hw.mainKeys=no
image.sysdir.1=system-images/android-~a/~a/x86_64/
tag.id=~a
disk.dataPartition.size=~aM
showDeviceFrame=no
vm.heapSize=256\n" name name ram api tag tag disk))
  (printf "~a uses emulator-~a\n" name port)
  (unless (option 'prepare-only)
    (putenv "ANDROID_AVD_HOME" avds)
    (putenv "ANDROID_USER_HOME" user)
    (putenv "ANDROID_EMULATOR_HOME" user)
    (apply run (path android "emulator/emulator.exe") "-avd" name "-port" port "-no-audio"
           "-no-snapshot" "-gpu" "swiftshader" "-no-boot-anim" "-no-metrics" (opt (option 'headless) "-no-window"))))
(case (and input (string->symbol input))
  [(16k) (emulator "moi16k" 35 "google_apis_ps16k" "5584" 3072 4096)]
  [(x86_64) (emulator "moi30" 30 "default" "5580" 2048 2048)]
  [(arm64-v8a) (emulator "moiarm" 30 "google_apis" "5582" 2048 2048)]
  [else (fail "Use moi emulator 16k, x86_64 or arm64-v8a.")])
