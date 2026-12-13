(library (day model)
  (export today civil day-key month-label month-start move-month day-label date-label
          clock-label parse-clock trim labels task id title due minutes tag starred? done? example?
          make-state get change reduce visible-tasks listed-tasks all-tasks page-size page-offset
          empty-task update-task editing? encode decode)
  (import (chezscheme))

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

  (define (get s key) (cdr (assq key s)))
  (define (change s . args)
    (if (null? args) s
        (apply change (cons (cons (car args) (cadr args)) (remq (assq (car args) s) s))
               (cddr args))))
  (define (make-state day)
    (change '() 'tasks (samples day) 'next 6 'today day 'day day 'night #f
            'filter 'all 'sort 'plan 'stars #f 'offset 0 'sheet #f 'draft #f
            'month (month-start day) 'clock "" 'error #f 'undo #f 'notice #f
            'shown #f 'loaded #f 'leaving #f 'wind 0 'awake #f 'active #f
            'highlight #f 'burst #f))
  (define (editing? s) (and (get s 'draft) (< (id (get s 'draft)) (get s 'next))))
  (define (all-tasks s)
    (filter (lambda (t) (= (due t) (get s 'day))) (get s 'tasks)))
  (define (listed-tasks s)
    (let ([items (all-tasks s)])
      (if (get s 'stars) (filter starred? items) items)))
  (define (visible-tasks s)
    (define (weight t)
      (+ (if (done? t) 10000 0)
         (case (get s 'sort)
           [(time) (or (minutes t) 1440)]
           [(star) (if (starred? t) 0 1)]
           [else 0])))
    (list-sort (lambda (a b) (< (weight a) (weight b)))
      (let ([items (listed-tasks s)])
        (case (get s 'filter)
          [(open) (remp done? items)] [(done) (filter done? items)] [else items]))))
  (define (page-size h) (max 1 (exact (floor (/ h 56)))))
  (define (page-offset s n count) (min (get s 'offset) (max 0 (- count n))))
  (define (dismiss s)
    (change s 'sheet #f 'draft #f 'error #f 'shown #f 'highlight #f 'clock ""))
  (define (open-sheet s key)
    ;; Reuse the open panel when the editor switches to the calendar.
    (change s 'sheet key 'shown (and (get s 'sheet) (get s 'shown))
            'notice #f 'error #f 'undo #f))
  (define (redraw s) (change s 'offset 0))
  (define (edit s t)
    (change (open-sheet s 'editor) 'draft t 'clock
      (if (minutes t) (format "~2,'0d:~2,'0d" (div (minutes t) 60) (mod (minutes t) 60)) "")))
  (define (save s)
    (let* ([t (get s 'draft)] [text (trim (title t))] [time (trim (get s 'clock))]
           [clock (parse-clock time)])
      (cond [(zero? (string-length text)) (change s 'error "Give your task a name")]
            [(> (string-length text) 180) (change s 'error "Use 180 characters or fewer")]
            [(and (not (equal? time "")) (not clock)) (change s 'error "Use 24-hour time, e.g. 16:30")]
            [else
             (let* ([new (update-task (update-task t 'title text) 'minutes clock)]
                    [items (if (editing? s)
                               (map (lambda (old) (if (= (id t) (id old)) new old)) (get s 'tasks))
                               (cons new (get s 'tasks)))]
                    [next (change (dismiss s) 'tasks items 'highlight (id t)
                            'next (max (+ 1 (id t)) (get s 'next)) 'day (due t)
                            'offset 0 'filter 'all 'stars #f)])
               (let find-index ([rest (visible-tasks next)] [i 0])
                 (if (or (null? rest) (= (id t) (id (car rest))))
                     (change next 'offset i)
                     (find-index (cdr rest) (+ i 1)))))])))
  (define (remove-tasks s pred notice)
    (change (dismiss s) 'tasks (remp pred (get s 'tasks))
            'undo (get s 'tasks) 'notice notice))
  (define (reduce s event)
    (define day (get s 'day))
    (define draft (get s 'draft))
    (define tasks (get s 'tasks))
    (define (arg) (cadr event))
    (define (item) (find (lambda (t) (= (id t) (arg))) tasks))
    (define (put key v) (change s 'draft (update-task draft key v) 'error #f))
    (case (car event)
      [(intro) (change s 'loaded #t)]
      [(shown) (if (get s 'sheet) (change s 'shown #t) s)]
      [(closed) (change s 'leaving #f)]
      [(tick)
       (if (= (arg) (get s 'today)) s
           (change s 'today (arg) 'day (if (= day (get s 'today)) (arg) day)))]
      [(night) (change s 'night (not (get s 'night)))]
      [(filter) (redraw (change s 'filter (arg)))]
      [(sort) (redraw (dismiss (change s 'sort (arg))))]
      [(stars) (redraw (dismiss (change s 'stars (not (get s 'stars)))))]
      [(organize) (open-sheet s 'organize)]
      [(calendar)
       (change (open-sheet s 'calendar) 'month (month-start (if draft (due draft) day)))]
      [(month) (change s 'month (move-month (get s 'month) (arg)))]
      [(date)
       (if draft (change (put 'date (arg)) 'sheet 'editor)
           (redraw (change (dismiss s) 'day (arg) 'filter 'all 'stars #f)))]
      [(scroll) (change s 'offset (max 0 (arg)))]
      [(add) (edit s (empty-task (get s 'next) day))]
      [(edit) (if (item) (edit s (item)) s)]
      [(title) (if (> (string-length (arg)) 180) (change s 'error "Use 180 characters or fewer")
                   (put 'title (arg)))]
      [(tag) (put 'tag (arg))]
      [(clock) (if (> (string-length (arg)) 8) (change s 'error "Use 24-hour time, e.g. 16:30")
                   (change s 'clock (arg) 'error #f))]
      [(priority) (put 'star (not (starred? draft)))]
      [(save) (if draft (save s) s)]
      [(back) (if (and (eq? 'calendar (get s 'sheet)) draft)
                  (change s 'sheet 'editor 'error #f)
                  (dismiss s))]
      [(star toggle)
       (let ([t (item)])
         (if (not t) s
           (let* ([check? (eq? (car event) 'toggle)]
                  [new (if check? (update-task t 'done (not (done? t)))
                           (update-task t 'star (not (starred? t))))])
             (change s 'tasks (map (lambda (old) (if (eq? old t) new old)) tasks)
                       'notice #f 'undo #f 'burst (and check? (done? new) (id t))))))]
      [(delete) (if draft (remove-tasks s (lambda (t) (= (id t) (id draft))) "Task deleted") s)]
      [(clear) (remove-tasks s (lambda (t) (and (= day (due t)) (done? t))) "Completed tasks cleared")]
      [(clean) (remove-tasks s example? "Examples removed")]
      [(undo) (if (get s 'undo) (change s 'tasks (get s 'undo) 'undo #f 'notice #f) s)]
      [(timeout) (change s 'notice #f 'undo #f)]
      [(settled) (change s 'burst #f 'highlight #f)]
      [(warning) (change s 'notice (arg) 'undo #f)]
      [else s]))

  (define (encode s)
    (list 'daybreak-v1 (get s 'next) (get s 'night) (get s 'sort)
      (map (lambda (t) (list (id t) (title t) (due t) (minutes t) (tag t)
                              (starred? t) (done? t) (example? t))) (get s 'tasks))))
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
    (change (make-state now) 'next (cadr data) 'night (caddr data)
      'sort (cadddr data) 'tasks (map (lambda (v) (apply task v)) (list-ref data 4)))))
