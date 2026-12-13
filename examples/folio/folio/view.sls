(library (folio view)
  (export view)
  (import (chezscheme) (folio model) (prefix (moi ui) ui:) (prefix (moi controls) ctl:)
          (prefix (moi navigation) n:) (prefix (moi navigation ui) v:)
          (prefix (moi layout) l:) (prefix (moi theme) t:)
          (prefix (moi text) txt:) (prefix (moi canvas) c:))

  (define paper
    (t:derive t:day
      '(color background #xf7f5ef) '(color surface #xfffefa) '(color control #xfffefa)
      '(color outline #xbbbbb5) '(color muted #x565f69) '(color text #x202945)
      '(color accent #x263a66) '(color accent-hover #x304978) '(color accent-pressed #x162448)
      '(color hover #xeaeaf0) '(color pressed #xdee1e9) '(color focus #xa04419)
      '(type control 16) '(type body 17) '(space control 46) '(space field 52)))
  (define (ink folder)
    (cond [(equal? folder "Travel") #x9d462d] [(equal? folder "Studio") #x3f578a] [else #x2c6957]))
  (define (first-line text)
    (let scan ([i 0])
      (if (or (= i (string-length text)) (char=? (string-ref text i) #\newline) (>= i 80))
          (substring text 0 i) (scan (+ i 1)))))
  (define (draw-line x y w size color text)
    (let* ([text (first-line text)] [breaks (txt:grapheme-breaks text)] [n (string-length text)])
      (let fit ([xs (reverse breaks)])
        (unless (zero? (car xs))
          (let* ([i (car xs)] [s (if (= i n) text (string-append (substring text 0 i) "…"))]
                 [b (c:measure-text size s)])
            (if (<= (l:width b) w) (c:label x (- y (* .5 (l:height b))) size color s)
                (fit (cdr xs))))))))
  (define (card item)
    (define (paint tree node)
      (let* ([b (ui:node-bounds node)] [x (l:x b)] [y (l:y b)] [w (l:width b)]
             [accent (ink (folder item))]
             [active? (and (ui:focus-visible? tree) (eq? node (ui:focused tree)))]
             [fill (cond [(eq? node (ui:pressed tree)) 'pressed]
                         [(eq? node (ui:hovered tree)) 'hover] [else 'surface])])
        (c:rounded-rect (l:inset b 1) 17 (if active? #xa04419 #xe3e0d9))
        (c:rounded-rect (l:inset b (if active? 3 2)) 16 (t:color paper fill))
        (c:rounded-rect (l:bounds (+ x 18) (+ y 18) 8 8) 4 accent)
        (draw-line (+ x 32) (+ y 22) (- w 62) 12 accent (string-upcase (folder item)))
        (draw-line (+ x 15) (+ y 49) (- w 32) 20 #x202945 (title item))
        (draw-line (+ x 15) (+ y 76) (- w 38) 14 #x565f69 (body item))))
    (ui:inset 'margin 3
      (ui:shared (note-id item)
        (ui:size #f #f
          (ui:paint paint
            (ui:button 'open (string-append (title item) ", " (folder item)) (list 'open (note-id item))))))))
  (define (choices key options selected action)
    (apply ui:row key 1 'center
      (map (lambda (item)
             (ui:selected (equal? item selected)
               (ui:type-style 'caption (ui:button item item (action item)))))
           options)))
  (define (library-view m visit)
    (let* ([search? (eq? 'search (n:name visit))]
           [items (visible m visit)] [q (n:state visit)])
      (ui:inset 'margin 12
        (ui:column 'home 6 'center
          (ui:size #f 52
            (ui:row 'head 8 'center
              (ui:type-style 'display (ui:label 'brand "Folio"))
              (ui:size 136 #f (ui:selected #t (ui:button 'new "+  New note" '(new))))))
          (ui:size #f 52
            (if search? (ctl:search-field 'query "Search your notes" q (lambda (s) (list 'search s)))
                (choices 'folders (cons "All" folders) q (lambda (s) (list 'filter s)))))
          (if (null? items)
              (ui:size #f #f (ui:label 'empty (if search? "No matching notes" "No notes in this folder")))
              (ui:memo 'notes items
                (lambda () (ui:lazy-column 'notes (list->vector items) note-id card 106))))
          (ui:size #f 48
            (v:tabs 'sections (navigation m) (lambda (tab) (if (eq? tab 'library) "Library" "Search"))))))))
  (define (editor m visit)
    (define row (n:state visit))
    (define heading
      (ui:type-style 'title
        (ui:field 'title "Title" (title row) (lambda (v) (list 'field 2 v)))))
    (ui:inset 'margin 18
      (ui:column 'edit 10 'center
        (ui:size #f 50
          (ui:row 'tools 6 'center
            (ui:button 'back "Back" '(back))
            (ui:button 'folder (folder row) '(pick))
            (ui:disabled (not (can-save? m))
              (ui:selected #t (ui:button 'save (if (pending m) "Saving…" "Save") '(save))))))
        (if (note-id row) (ui:shared (note-id row) heading) heading)
        (ui:size #f #f (ui:type-style 'body
          (ui:on-submit '(save)
            (ui:text-area 'body "Write something…" (body row) (lambda (v) (list 'field 3 v)))))))))
  (define (view m screen area)
    (define (render visit)
      (if (eq? 'note (n:name visit)) (editor m visit) (library-view m visit)))
    (define page
      (ctl:safe-content 'safe area
        (ctl:loading 'content (and (eq? (pending m) 'loading) "Opening Folio…")
          (lambda () (ui:inert (pending m) (v:host 'pages (navigation m) (l:width area) render))))))
    (define sheet
      (and (eq? (layer m) 'folders)
        (ctl:sheet-panel 'folders screen area 166
          (ui:column 'folder-list 8 'center
            (ui:type-style 'title (ui:label 'heading "Move to folder"))
            (ui:size #f 50 (choices 'options folders (folder (draft m))
                             (lambda (s) (list 'field 1 s))))
            (ui:button 'close "Close" '(close))))))
    (define question
      (and (eq? (layer m) 'discard)
        (ui:size 300 196
          (ui:surface 'surface 'solid 16
            (ui:column 'options 6 'center
              (ui:label 'question "Discard your changes?")
              (ui:selected #t (ui:button 'keep "Keep editing" '(close)))
              (ui:button 'discard "Discard" '(discard)))))))
    (ui:themed paper
      (v:dialog 'prompt
        (v:bottom-sheet 'move page
          (or sheet (and (notice m)
                      (ctl:sheet-panel 'error screen area 96
                        (ui:column 'problem 4 'center (ui:label 'message (notice m))
                          (ui:button 'ok "Close" '(acknowledge))))))
          (if (notice m) '(acknowledge) '(close)))
        question '(close)))))
