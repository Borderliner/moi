;; Feed the real Tally reducer a stream of completed text reports.
;; No native chooser, user data or worker scheduling in this measurement.
(import (chezscheme) (prefix (moi) moi/) (prefix (moi view) view/)
        (moi private trace) (tally report))
(define reports 0)
(define (drive state event)
  (case (car event)
    [(start) (moi/with-effects (update state event) (moi/after 'report .25))]
    [(timer)
     (case (cadr event)
       [(report)
        (when (zero? reports) (stage! 'report))
        (set! reports (+ reports 1))
        (let* ([text (string-append "A short document " (make-string reports #\x))]
               [summary (list (format "Words   ~a" (count-words text))
                              (format "Characters   ~a" (string-length text)))]
               [next (update state (list 'worker 'file 'done (list "report.txt" summary)))])
          (moi/with-effects next (moi/after (if (< reports 40) 'report 'done) .001)))]
       [(done) (finish!) state]
       [else state])]
    [else (update state event)]))
(view/run (make-report) drive view)
