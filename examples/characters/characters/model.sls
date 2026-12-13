(library (characters model)
  (export initial update describe-text page-text page-summary page-codes page-ready?)
  (import (chezscheme) (prefix (moi state) m:) (prefix (moi async) a:)
          (prefix (moi text) txt:))

  (m:define-model page [text "Cafe\x301; 👋🏽"] [summary "Reading text…"] [codes "…"] [ready? #f])
  (define initial (make-page))

  (define (describe-text text)
    (let ([n (string-length text)])
      (list text
        (format "Graphemes  ~a   ·   Code points  ~a" (txt:grapheme-count text) n)
        (with-output-to-string
          (lambda ()
            (do ([i 0 (+ i 1)]) ((= i (min 20 n)))
              (unless (zero? i) (display "   "))
              (display (string-upcase (format "U+~4,'0x" (char->integer (string-ref text i))))))
            (when (> n 20) (display "   …")))))))

  (define (edit page text)
    ;; Retain the last result during its exit. Rapid edits replace one timer.
    (m:with-effects (page-update page [text text] [ready? #f])
      (if (string=? text "") (m:cancel 'settle) (m:after 'settle .18))))

  (define (step page event)
    (m:event-case event
      [(start) (edit page (page-text page))]
      [(edit text) (edit page text)]
      [(worker key status result)
       (if (and (eq? key 'describe-text) (eq? status 'done) (equal? (car result) (page-text page)))
           (page-update page [summary (cadr result)] [codes (caddr result)] [ready? #t])
           page)]
      [else page]))

  (define (update page event)
    (m:extend-effects [next (step page event)]
      (let ([due? (m:event-case event [(timer key dt) (eq? key 'settle)] [else #f])])
        (m:effects next
          ;; Any edit cancels the previous worker, even before the next timer.
          [(or due? (eq? (car event) 'edit))
           (a:perform-when (and due? (not (string=? (page-text next) "")))
             ['describe-text] (report stopped?)
             (describe-text (page-text next)))])))))
