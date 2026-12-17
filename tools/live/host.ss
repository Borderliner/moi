(import (chezscheme) (prefix (moi) moi:) (prefix (moi view) view/)
        (prefix (moi build) build/)
        (prefix (moi ui) ui/) (prefix (moi system) system/)
        (prefix (moi window) window/) (prefix (moi display) display/)
        (prefix (moi documents) documents/) (prefix (moi permissions) permissions/)
        (prefix (moi menus) menus/)
        (prefix (moi share) share/)
        (prefix (moi notifications) notifications/)
        (prefix (moi media-session) media-session/)
        (prefix (moi ui tree) legacy-tree:)
        (prefix (moi container) legacy-container:)
        (prefix (moi container tree) legacy-container-tree:)
        (prefix (moi private language) app:)
        (prefix (moi canvas) c:) (prefix (moi android) android:)
        (moi storage) (prefix (moi files) fs:)
        (prefix (moi clipboard) clip:) (prefix (moi gamepad) pad:)
        (prefix (moi camera) camera:) (prefix (moi database) db:) (prefix (moi http) http:)
        (prefix (moi playback) player:)
        (prefix (moi navigation) nav:) (prefix (moi navigation ui) screen:)
        (prefix (moi controls) controls:) (prefix (moi diagnostics) diagnostics:)
        (prefix (moi reactive) r:) (prefix (moi syntax) syn:) (prefix (moi fields) fields:)
        (prefix (moi websocket) ws:) (prefix (moi json) json:) (prefix (moi async) a:) (moi private session))
(suppress-greeting #t)

;; Reject a bad view on a disposable tree before handing it the running tree.
(define (check mode view model)
  (unless (memq mode '(canvas legacy))
    (let* ([screen (c:viewport)] [safe (c:safe-area)]
           [description (case mode
                          [(viewport) (view model screen safe)]
                          [(safe) (view model safe)]
                          [else (view model)])])
      (view/reconcile! (view/make-tree) description (if (eq? mode 'viewport) screen safe)))))
(serve (or (getenv "MOI_LIVE_DIR") (string-append (preferences-directory "live") "moi-live")) check)
