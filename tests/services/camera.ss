(import (chezscheme) (only (moi test) expect) (prefix (moi camera) cam:) (prefix (moi files) fs:)
        (prefix (moi canvas) c:) (prefix (moi layout) l:) (moi storage)
        (only (moi private native) poll seconds present log-line delay-ms)
        (prefix (moi permissions) permissions:)
        (only (moi private permissions) deliver-permission)
        (probe))

(define (wait-for test)
  (let ([end (+ (seconds) 15)])
    (let loop ()
      (let ([code (poll)])
        (cond [(test code) (void)]
              [(> (seconds) end) (error 'wait "camera timeout" (cam:status))]
              [else (delay-ms 10) (loop)])))))
(define (receive device)
  (let ([state (cam:open! device)])
    (unless (memq state '(pending ready)) (error 'open "unexpected camera state" state)))
  (wait-for
    (lambda (code)
      (unless (memq (cam:status) '(pending ready))
        (error 'frame "cannot obtain a frame" (cam:status)))
      (cam:update!)))
  (expect (eq? (cam:status) 'ready))
  (expect (eq? (cam:open! device) 'busy)))

(run-probe
  (lambda ()
    (define windows? (eq? (machine-type) 'ta6nt))
    (define root (fs:open-root "moi-camera-test"))
    (define file (format "frame-~x-~x.png" (get-process-id) (random 999999)))
    (define devices (cam:devices))
    (define path (preferences-directory "moi-camera-test"))
    (define (write-marker name)
      (call-with-output-file (string-append path name) (lambda (p) (display "ok" p)) 'replace))
    (when (and (not windows?) (null? devices)) (error 'test "expected an emulated camera"))
    (check-fails cam:png)
    (expect (not (cam:update!)))
    (let ([expected (cond [windows? 'unavailable]
                          [(file-exists? (string-append path "deny")) 'denied]
                          [else 'granted])]
          [events '()])
      (expect (eq? (permissions:status 'camera) expected))
      (check-fails (lambda () (permissions:status 'typo)))
      ((permissions:request 'camera) (lambda (event) (set! events (cons event events))))
      (unless windows?
        (expect (permissions:pending?))
        (expect (eq? (permissions:status 'camera) 'busy))
        (let ([reply #f])
          (permissions:request! 'camera (lambda (result) (set! reply result)))
          (expect (eq? reply 'busy)))
        (expect (eq? (cam:open! (car devices)) 'busy))
        (wait-for (lambda (_) (deliver-permission))))
      (expect (not (permissions:pending?)))
      (expect (not (deliver-permission)))
      (expect events => (list (list 'permission 'camera expected))))
    (cond
      [windows?
       (expect (null? devices))
       (expect (= 1 ((foreign-procedure "moi_camera_test_frame" () int))))
       (expect (and (= 48 (cam:width)) (= 64 (cam:height))))]
      [else
       (log-line (format "emulated devices ~s" (map cam:device-position devices)))
       (unless (file-exists? (string-append path "deny"))
         (receive (car devices)))])
    (cond
      [(and (not windows?) (file-exists? (string-append path "deny")))
       (cam:open! (car devices))
       (wait-for (lambda (_) (eq? (cam:status) 'denied)))
       (expect (not (cam:update!)))]
      [else
       (expect (and (positive? (cam:width)) (positive? (cam:height))))
       (expect (cam:preview (l:bounds 0 0 320 240)))
       (present)
       (cam:save! root file)
       (let ([png (fs:read-bytes root file)])
         (expect (> (bytevector-length png) 80))
         (expect (= (bytevector-u32-ref png 0 'big) #x89504e47))
         (expect (= (bytevector-u32-ref png 16 'big) (cam:width)))
         (expect (= (bytevector-u32-ref png 20 'big) (cam:height))))
       (fs:remove-file! root file)
       (if windows?
           (begin
             ((foreign-procedure "moi_camera_test_remove" () void))
             (wait-for (lambda (_) (eq? (cam:status) 'disconnected))))
           (begin
             (write-marker "preview")
             (wait-for (lambda (code) (= code 3)))
             (expect (eq? (cam:status) 'closed))
             (write-marker "paused")
             (wait-for (lambda (code) (= code 4)))
             (receive (car (cam:devices)))))])
    (cam:close!)
    (cam:close!)
    (expect (eq? (cam:status) 'closed))
    (expect (not (cam:preview (l:bounds 0 0 100 100))))
    (check-fails cam:png)))
