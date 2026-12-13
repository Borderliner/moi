(import (chezscheme) (prefix (moi) moi:) (prefix (moi ui) ui:)
        (prefix (moi layout) l:) (prefix (moi theme) t:)
        (prefix (moi camera) cam:) (prefix (moi files) fs:))

(define photos (fs:open-root "Camera"))
(moi:define-model screen [mode 'idle] [frame 0])
(define (finish mode)
  (cam:close!)
  (moi:with-effects (screen-update (make-screen) [mode mode]) (moi:cancel 'preview)))
(define (update s event)
  (moi:event-case event
    [(open)
     (let* ([devices (cam:devices)]
            [back (find (lambda (item) (eq? (cam:device-position item) 'back)) devices)]
            [state (if (null? devices) 'unavailable (cam:open! (or back (car devices))))])
       (if (memq state '(ready pending))
           (moi:with-effects (screen-update s [mode 'pending]) (moi:every 'preview 1/30))
           (finish state)))]
    [(timer key dt)
     (case (cam:status)
       [(pending) s]
       [(ready) (if (cam:update!)
                    (screen-update s [mode 'preview] [frame (+ 1 (screen-frame s))]) s)]
       [else (finish (cam:status))])]
    [(save)
     (guard (e [else (finish 'error)])
       (cam:save! photos "snapshot.png")
       (finish 'saved))]
    [(pause) (finish 'idle)]
    [(close) (finish 'idle)]
    [(stop) (finish 'idle)]
    [else s]))

(define (preview tree node)
  (when (positive? (cam:width))
    (let* ([box (ui:node-bounds node)]
           [scale (min (/ (l:width box) (cam:width)) (/ (l:height box) (cam:height)))]
           [w (* scale (cam:width))] [h (* scale (cam:height))])
      (cam:preview
        (l:bounds (+ (l:x box) (/ (- (l:width box) w) 2))
                  (+ (l:y box) (/ (- (l:height box) h) 2)) w h)))))

(define (view s)
  (define mode (screen-mode s))
  (define title
    (case mode
      [(pending) "Waiting for camera"]
      [(preview) "Preview"]
      [(saved) "Saved snapshot.png"]
      [(error) "Could not save photo"]
      [(denied) "Permission denied"]
      [(disconnected unavailable) "Camera unavailable"]
      [else "Camera"]))
  (ui:themed t:night
    (ui:inset 'page 'lg
      (ui:column 'camera 'md 'center
        (ui:type-style 'title (ui:label 'title title))
        (ui:size #f (l:flex 1) (ui:canvas 'frame preview))
        (if (eq? mode 'preview)
            (ui:selected #t (ui:button 'save "Save photo" '(save)))
            (ui:disabled (eq? mode 'pending) (ui:button 'open "Open camera" '(open))))
        (ui:disabled (not (memq mode '(pending preview))) (ui:button 'close "Close" '(close)))))))

(ui:run (make-screen) update view)
