(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
        (prefix (moi navigation) n:) (prefix (moi files) fs:)
        (prefix (moi database) db:) (folio model) (folio view))

(define root #f)
(define (insert! db row)
  (db:execute! db "INSERT INTO note(folder,title,body) VALUES(?,?,?)"
               (folder row) (title row) (body row)))
(define (migrate! db)
  (db:execute! db "CREATE TABLE note(id INTEGER PRIMARY KEY,folder TEXT NOT NULL,title TEXT NOT NULL,body TEXT NOT NULL)")
  (db:execute! db "CREATE TABLE session(id INTEGER PRIMARY KEY, snapshot TEXT NOT NULL)")
  (for-each (lambda (item) (insert! db item))
    '(#(#f "Home" "A quieter Sunday" "Put the kettle on.\nLeave the phone on the shelf.\nWalk to the bakery before nine.")
      #(#f "Travel" "A morning in Yazd" "بادگیرهای یزد\nThe shadows of the wind towers stretch all the way across the square.")
      #(#f "Studio" "Notes on color" "Ink blue for the shadows, apricot for the edges of buildings at sunset."))))
(define (all-notes db)
  (db:query db "SELECT id,folder,title,body FROM note ORDER BY id DESC"))
(define (job key proc)
  (db:perform key root "folio.db" (list migrate!) (lambda (db report stopped?) (proc db))))
(define (load-notes db)
  (let* ([rows (all-notes db)] [result (db:query db "SELECT snapshot FROM session WHERE id=1")]
         [saved (and (pair? result)
                  (guard (e [else #f]) (read (open-input-string (vector-ref (car result) 0)))))])
    (loaded rows saved)))
(define (remember! db m)
  (db:execute! db "INSERT OR REPLACE INTO session(id,snapshot) VALUES(1,?)"
    (with-output-to-string (lambda () (write (n:snapshot (navigation m)))))))
(define (save db m)
  (db:transaction db
    (lambda ()
      (let ([row (draft m)])
        (if (note-id row)
            (db:execute! db "UPDATE note SET folder=?,title=?,body=? WHERE id=?"
                         (folder row) (title row) (body row) (note-id row))
            (insert! db row)))
      ;; Commit the note and its return destination together.
      (let ([next (committed m (all-notes db))])
        (remember! db next)
        next))))
(define (worker m key status value)
  (case status
    [(done)
     (case key
       [(load) (finish-load m value)]
       [(save) value]
       [else m])]
    [(failed timeout)
     (case key
       [(load) (set! root #f) (fail m "Could not open the notebook")]
       [(save) (fail m "Save failed. Your draft is still open.")]
       [else (if (pending m) m (fail m "Could not save this draft"))])]
    [else m]))
(define (update m event)
  (case (car event)
    [(start)
     (guard (e [else (fail m "Storage unavailable")])
       (set! root (fs:open-root (or (getenv "FOLIO_STORE") "Folio")))
       (m:with-effects (busy m 'loading) (job 'load load-notes)))]
    [(worker) (apply worker m (cdr event))]
    [(pause timer)
     (if (or (pending m) (not root)) m
         (m:with-effects m (job 'checkpoint (lambda (db) (remember! db m)))))]
    [(save)
     (cond [(not root) (fail m "Storage unavailable")]
           [(or (pending m) (not (can-save? m))) m]
           [else (m:with-effects (busy m 'saving) (m:cancel 'draft)
                   (job 'save (lambda (db) (save db m))))])]
    [else
     (let ([next (change m event)])
       (cond [(eq? (navigation next) (navigation m)) next]
             [(eq? (n:transition (navigation next)) 'drag) next]
             [else (m:with-effects next (m:after 'draft .35))]))]))

(ui:system-bars! #t #t)
(ui:run-viewport initial update view)
