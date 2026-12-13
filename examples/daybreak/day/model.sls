(library (day model)
  (export today civil day-key month-label month-start move-month day-label date-label
          clock-label parse-clock trim labels task id title due minutes tag starred? done? example?
          plan-tasks plan-next plan-today plan-day plan-night plan-filter plan-sort plan-stars
          plan-offset plan-sheet plan-draft plan-month plan-clock plan-error plan-notice plan-undo
          plan-shown plan-loaded plan-leaving plan-wind plan-awake plan-active plan-highlight plan-burst
          plan-update make-state reduce visible-tasks listed-tasks all-tasks page-size page-offset
          empty-task update-task editing? encode decode)
  (import (chezscheme) (prefix (moi state) moi:))

  ;; Calendar dates are local year/month/day converted to UTC day numbers.
  ;; Adding one date stays correct across local daylight-saving transitions.
  (define (day-key year month day)
    (div (time-second (date->time-utc (make-date 0 0 0 12 day month year 0))) 86400))
  (define (today)
    (let ([d (current-date)]) (day-key (date-year d) (date-month d) (date-day d))))
  (define (civil day) (time-utc->date (make-time 'time-utc 0 (+ 43200 (* 86400 day))) 0))
  (define months '#("" "January" "February" "March" "April" "May" "June"
                    "July" "August" "September" "October" "November" "December"))
  (define weekdays '#("Sunday" "Monday" "Tuesday" "Wednesday" "Thursday" "Friday" "Saturday"))
  (define (month-label day)
    (let ([d (civil day)]) (format "~a ~a" (vector-ref months (date-month d)) (date-year d))))
  (define (month-start day) (- (+ 1 day) (date-day (civil day))))
  (define (move-month day delta)
    (month-start (+ (month-start day) (if (positive? delta) 32 -1))))
  (define (date-label day)
    (let ([d (civil day)])
      (format "~a, ~a ~a" (vector-ref weekdays (date-week-day d))
              (substring (vector-ref months (date-month d)) 0 3) (date-day d))))
  (define (day-label day now)
    (case (- day now)
      [(0) "Today"] [(-1) "Yesterday"] [(1) "Tomorrow"]
      [else (let ([d (civil day)])
              (format "~a ~a" (substring (vector-ref months (date-month d)) 0 3) (date-day d)))]))
  (define (clock-label m)
    (if m (format "~a:~2,'0d ~a" (+ 1 (mod (- (div m 60) 1) 12))
                  (mod m 60) (if (< m 720) "AM" "PM")) "Anytime"))
  (define (trim s)
    (let loop ([i 0] [j (string-length s)])
      (cond [(= i j) ""]
            [(char-whitespace? (string-ref s i)) (loop (+ i 1) j)]
            [(char-whitespace? (string-ref s (- j 1))) (loop i (- j 1))]
            [else (substring s i j)])))
  (define (parse-clock s)
    (let* ([text (trim s)] [n (string-length text)])
      (and (memv n '(4 5)) (char=? (string-ref text (- n 3)) #\:)
           (let* ([a (substring text 0 (- n 3))] [b (substring text (- n 2) n)]
                  [h (string->number a)] [m (string->number b)])
             (and (for-all (lambda (c) (char<=? #\0 c #\9)) (string->list (string-append a b)))
                  (< h 24) (< m 60) (+ (* 60 h) m))))))
  (define labels '#("Personal" "Work" "Health" "Study"))
  (define-record-type (item task item?)
    (fields (immutable number id) (immutable text title) (immutable date due)
            (immutable clock minutes) (immutable group tag) (immutable star starred?)
            (immutable checked done?) (immutable sample example?)))
  (define (empty-task n day) (task n "" day #f 0 #f #f #f))
  (define (update-task t property value)
    (task (id t)
      (if (eq? property 'title) value (title t))
      (if (eq? property 'date) value (due t))
      (if (eq? property 'minutes) value (minutes t))
      (if (eq? property 'tag) value (tag t))
      (if (eq? property 'star) value (starred? t))
      (if (eq? property 'done) value (done? t))
      (and (example? t) (memq property '(done star)) #t)))
  (define (samples day)
    (list (task 1 "Plan the weekend trip" day 570 0 #t #f #t)
          (task 2 "Send the project brief" day 660 1 #f #f #t)
          (task 3 "Evening run" day 1050 2 #t #f #t)
          (task 4 "Read a chapter" day 1230 3 #f #f #t)
          (task 5 "Water the plants" day 495 0 #f #t #t)))

  (moi:define-model plan
    [tasks '()] [next 6] [today 0] [day 0] [night #f]
    [filter 'all] [sort 'plan] [stars #f] [offset 0] [sheet #f] [draft #f]
    [month 0] [clock ""] [error #f] [notice #f] [undo #f]
    [shown #f] [loaded #f] [leaving #f] [wind 0] [awake #f] [active #f]
    [highlight #f] [burst #f])
  (define (make-state day)
    (plan-update (make-plan) [tasks (samples day)] [today day] [day day]
      [month (month-start day)]))
  (define (editing? s) (and (plan-draft s) (< (id (plan-draft s)) (plan-next s))))
  (define (all-tasks s)
    (filter (lambda (t) (= (due t) (plan-day s))) (plan-tasks s)))
  (define (listed-tasks s)
    (let ([items (all-tasks s)])
      (if (plan-stars s) (filter starred? items) items)))
  (define (visible-tasks s)
    (define (weight t)
      (+ (if (done? t) 10000 0)
         (case (plan-sort s)
           [(time) (or (minutes t) 1440)]
           [(star) (if (starred? t) 0 1)]
           [else 0])))
    (list-sort (lambda (a b) (< (weight a) (weight b)))
      (let ([items (listed-tasks s)])
        (case (plan-filter s)
          [(open) (remp done? items)] [(done) (filter done? items)] [else items]))))
  (define (page-size h) (max 1 (exact (floor (/ h 56)))))
  (define (page-offset s n count) (min (plan-offset s) (max 0 (- count n))))
  (define (dismiss s)
    (plan-update s [sheet #f] [draft #f] [error #f] [shown #f] [highlight #f] [clock ""]))
  (define (open-sheet s key)
    ;; Reuse the open panel when the editor switches to the calendar.
    (plan-update s [sheet key] [shown (and (plan-sheet s) (plan-shown s))]
      [notice #f] [error #f] [undo #f]))
  (define (redraw s) (plan-update s [offset 0]))
  (define (edit s t)
    (plan-update (open-sheet s 'editor) [draft t]
      [clock (if (minutes t) (format "~2,'0d:~2,'0d" (div (minutes t) 60) (mod (minutes t) 60)) "")]))
  (define (save s)
    (let* ([t (plan-draft s)] [text (trim (title t))] [time (trim (plan-clock s))]
           [clock (parse-clock time)])
      (cond [(zero? (string-length text)) (plan-update s [error "Give your task a name"])]
            [(> (string-length text) 180) (plan-update s [error "Use 180 characters or fewer"])]
            [(and (not (equal? time "")) (not clock)) (plan-update s [error "Use 24-hour time, e.g. 16:30"])]
            [else
             (let* ([new (update-task (update-task t 'title text) 'minutes clock)]
                    [items (if (editing? s)
                               (map (lambda (old) (if (= (id t) (id old)) new old)) (plan-tasks s))
                               (cons new (plan-tasks s)))]
                    [next (plan-update (dismiss s) [tasks items] [highlight (id t)]
                            [next (max (+ 1 (id t)) (plan-next s))] [day (due t)]
                            [offset 0] [filter 'all] [stars #f])])
               (let find-index ([rest (visible-tasks next)] [i 0])
                 (if (or (null? rest) (= (id t) (id (car rest))))
                     (plan-update next [offset i])
                     (find-index (cdr rest) (+ i 1)))))])))
  (define (remove-tasks s pred notice)
    (plan-update (dismiss s) [tasks (remp pred (plan-tasks s))]
      [undo (plan-tasks s)] [notice notice]))
  (define (reduce s event)
    (define day (plan-day s))
    (define draft (plan-draft s))
    (define tasks (plan-tasks s))
    (define (item key) (find (lambda (t) (= (id t) key)) tasks))
    (define (put key v) (plan-update s [draft (update-task draft key v)] [error #f]))
    (define (toggle key check?)
      (let ([t (item key)])
        (if (not t) s
            (let ([new (if check? (update-task t 'done (not (done? t)))
                           (update-task t 'star (not (starred? t))))])
              (plan-update s [tasks (map (lambda (old) (if (eq? old t) new old)) tasks)]
                [notice #f] [undo #f] [burst (and check? (done? new) key)])))))
    (moi:event-case event
      [(intro) (plan-update s [loaded #t])]
      [(shown) (if (plan-sheet s) (plan-update s [shown #t]) s)]
      [(closed) (plan-update s [leaving #f])]
      [(tick now)
       (if (= now (plan-today s)) s
           (plan-update s [today now] [day (if (= day (plan-today s)) now day)]))]
      [(night) (plan-update s [night (not (plan-night s))])]
      [(filter mode) (redraw (plan-update s [filter mode]))]
      [(sort mode) (redraw (dismiss (plan-update s [sort mode])))]
      [(stars) (redraw (dismiss (plan-update s [stars (not (plan-stars s))])))]
      [(organize) (open-sheet s 'organize)]
      [(calendar)
       (plan-update (open-sheet s 'calendar) [month (month-start (if draft (due draft) day))])]
      [(month delta) (plan-update s [month (move-month (plan-month s) delta)])]
      [(date date)
       (if draft (plan-update (put 'date date) [sheet 'editor])
           (redraw (plan-update (dismiss s) [day date] [filter 'all] [stars #f])))]
      [(scroll position) (plan-update s [offset (max 0 position)])]
      [(add) (edit s (empty-task (plan-next s) day))]
      [(edit key) (cond [(item key) => (lambda (t) (edit s t))] [else s])]
      [(title text)
       (if (> (string-length text) 180) (plan-update s [error "Use 180 characters or fewer"])
           (put 'title text))]
      [(tag category) (put 'tag category)]
      [(clock text)
       (if (> (string-length text) 8) (plan-update s [error "Use 24-hour time, e.g. 16:30"])
           (plan-update s [clock text] [error #f]))]
      [(priority) (put 'star (not (starred? draft)))]
      [(save) (if draft (save s) s)]
      [(back) (if (and (eq? 'calendar (plan-sheet s)) draft)
                  (plan-update s [sheet 'editor] [error #f])
                  (dismiss s))]
      [(star key) (toggle key #f)]
      [(toggle key) (toggle key #t)]
      [(delete) (if draft (remove-tasks s (lambda (t) (= (id t) (id draft))) "Task deleted") s)]
      [(clear) (remove-tasks s (lambda (t) (and (= day (due t)) (done? t))) "Completed tasks cleared")]
      [(clean) (remove-tasks s example? "Examples removed")]
      [(undo) (if (plan-undo s) (plan-update s [tasks (plan-undo s)] [undo #f] [notice #f]) s)]
      [(timeout) (plan-update s [notice #f] [undo #f])]
      [(settled) (plan-update s [burst #f] [highlight #f])]
      [(warning message) (plan-update s [notice message] [undo #f])]
      [else s]))

  (define (encode s)
    (list 'daybreak-v1 (plan-next s) (plan-night s) (plan-sort s)
      (map (lambda (t) (list (id t) (title t) (due t) (minutes t) (tag t)
                              (starred? t) (done? t) (example? t))) (plan-tasks s))))
  (define (decode now data)
    (define ids (make-eqv-hashtable))
    (define (valid? item)
      (and (list? item) (= 8 (length item))
           (apply (lambda (i t d m group star done sample)
             (and (fixnum? i) (< 0 i (cadr data)) (not (hashtable-contains? ids i))
                  (begin (hashtable-set! ids i #t) #t)
                  (string? t) (<= 1 (string-length t) 180)
                  (fixnum? d) (<= -100000 d 300000)
                  (or (not m) (and (fixnum? m) (<= 0 m 1439)))
                  (fixnum? group) (<= 0 group 3) (boolean? star) (boolean? done) (boolean? sample)))
             item)))
    (unless (and (list? data) (= 5 (length data)) (eq? 'daybreak-v1 (car data))
                 (fixnum? (cadr data)) (> (cadr data) 0) (boolean? (caddr data))
                 (memq (cadddr data) '(plan time star)) (list? (list-ref data 4))
                 (for-all valid? (list-ref data 4)))
      (error 'daybreak "Invalid task data"))
    (plan-update (make-state now) [next (cadr data)] [night (caddr data)]
      [sort (cadddr data)] [tasks (map (lambda (v) (apply task v)) (list-ref data 4))])))
