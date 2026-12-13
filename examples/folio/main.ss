(import (chezscheme) (prefix (moi) m:) (prefix (moi ui) ui:)
        (prefix (moi navigation) n:) (prefix (moi files) fs:)
        (prefix (moi database) db:) (folio model) (folio view))

(define database #f)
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
(define (all-notes)
  (db:query database "SELECT id,folder,title,body FROM note ORDER BY id DESC"))
(define (start)
  (guard (e [else (fail initial "Could not open the notebook")])
    (set! database (db:open-database (fs:open-root (or (getenv "FOLIO_STORE") "Folio")) "folio.db" (list migrate!)))
    (let* ([rows (all-notes)] [result (db:query database "SELECT snapshot FROM session WHERE id=1")]
           [saved (and (pair? result)
                    (guard (e [else #f]) (read (open-input-string (vector-ref (car result) 0)))))])
      (loaded rows saved))))
(define (remember! m)
  (db:execute! database "INSERT OR REPLACE INTO session(id,snapshot) VALUES(1,?)"
    (with-output-to-string (lambda () (write (n:snapshot (navigation m)))))))
(define (checkpoint m)
  (guard (e [else (fail m "Could not save this draft")])
    (when database (remember! m))
    m))
(define (save m)
  (guard (e [else (fail m "Could not save. Your draft is still open.")])
    (db:transaction database
      (lambda ()
        (let ([row (draft m)])
          (if (note-id row)
              (db:execute! database "UPDATE note SET folder=?,title=?,body=? WHERE id=?"
                           (folder row) (title row) (body row) (note-id row))
              (insert! database row)))
        ;; Commit the note and its return destination together.
        (let ([next (committed m (all-notes))])
          (remember! next)
          next)))))
(define (update m event)
  (case (car event)
    [(start) (start)]
    [(pause timer) (checkpoint m)]
    [(stop)
     (checkpoint m)
     (when database (db:close! database))
     m]
    [(save) (if (can-save? m) (save m) m)]
    [else
     (let ([next (change m event)])
       (cond [(eq? (navigation next) (navigation m)) next]
             [(eq? (n:transition (navigation next)) 'drag) next]
             [else (m:with-effects next (m:after 'draft .35))]))]))

(ui:system-bars! #t #t)
(ui:run-sized initial update view)
