(library (moi controls)
  (export search-field dropdown date-picker time-picker card grid split-view
          tabs navigation-bar drawer dialog bottom-sheet safe-content sheet-panel
          tooltip toast snackbar skeleton loading)
  (import (chezscheme) (prefix (moi container tree) tree:) (prefix (moi layout) l:)
          (only (moi navigation ui) drawer dialog bottom-sheet)
          (only (moi container tree) tooltip))

  (define card
    (case-lambda
      [(key content) (card key 'md content)]
      [(key padding content) (tree:surface key 'solid padding content)]))
  (define (length-value? v) (and (real? v) (finite? (inexact v)) (>= v 0)))
  ;; Keep a viewport-sized root so modal scrims span the entire window.
  ;; Apply insets to the interactive content only.
  (define (safe-content key safe child)
    (tree:inherit-actions child
      (tree:stack key 'left 'start
        (tree:offset (l:x safe) (l:y safe)
          (tree:size (l:width safe) (l:height safe) (tree:stack 'body 'center 'center child))))))
  (define (sheet-panel key screen safe height child)
    (unless (and (length-value? height) (positive? height))
      (error 'sheet-panel "expected a positive content height"))
    (let* ([bottom (max 12 (- (l:height screen) (l:y safe) (l:height safe)))]
           [edge (max 16 (l:x safe) (- (l:width screen) (l:x safe) (l:width safe)))]
           [width (max 0 (- (l:width screen) (* 2 edge)))]
           [h (max 0 (min height (- (l:height screen) bottom 32 (l:y safe))))])
      ;; Push the rounded lower corners past the viewport. Keep a separate
      ;; wrapper around the body so any key is valid for the caller's child.
      (tree:size #f (+ 32 h bottom)
        (tree:stack key 'center 'start
          (tree:offset 0 20 (card 'surface (tree:spacer 'fill)))
          (tree:size width h (tree:offset 0 32 (tree:stack 'body 'center 'center child)))))))
  (define (grid key width minimum height gap children)
    (unless (and (for-all length-value? (list width minimum height gap))
                 (positive? minimum) (positive? height) (list? children))
      (error 'grid "expected width, positive cell width and height, gap and list of elements"))
    (let* ([n (length children)]
           [columns (max 1 (min n (exact (floor (/ (+ width gap) (+ minimum gap))))))]
           [rows (div (+ n columns -1) columns)])
      (tree:size #f (+ (* rows height) (* gap (max 0 (- rows 1))))
        (tree:matrix key columns gap children))))
  (define (split-view key width breakpoint gap first second)
    (unless (and (for-all length-value? (list width breakpoint gap)) (positive? breakpoint))
      (error 'split-view "expected width, positive breakpoint and gap"))
    (tree:matrix key (if (>= width breakpoint) 2 1) gap (list first second)))
  (define (tabs key items value choose)
    (options 'tabs items value)
    (tree:size #f 52
      (apply tree:row key 4 'center
        (map (lambda (item)
               (tree:selected (equal? (car item) value)
                 (tree:button (car item) (cdr item) (choose (car item)))))
             items))))
  (define (navigation-bar key items value choose)
    (tree:size #f 68 (card key 8 (tabs 'destinations items value choose))))

  ;; Keep dismissal and timing explicit. The surface consumes taps on the
  ;; message itself so an overlay never invokes a control underneath.
  (define (notice key height content)
    (tree:size #f height
      (tree:enter-from 0 16 'quick
        (tree:gestures (lambda (event) #f) (tree:surface key 'solid 8 content)))))
  (define (toast key text)
    (notice key 52 (tree:label 'message text)))
  (define (snackbar key text action-label action)
    (notice key 68
      (tree:row 'notice 4 'center
        (tree:label 'message text)
        (tree:size 104 #f (tree:selected #t (tree:button 'action action-label action))))))
  (define (skeleton key height)
    (unless (and (length-value? height) (positive? height))
      (error 'skeleton "expected a positive height"))
    (tree:size #f height (tree:placeholder key)))
  (define (loading key status content)
    (if status
        (tree:inset key 16
          (tree:column 'loading 12 'center
            (tree:label 'status status)
            (skeleton 'title 28)
            (skeleton 'body 80)
            (skeleton 'footer 20)))
        (let ([page (content)])
          (tree:inherit-actions page (tree:stack key 'center 'center page)))))

  ;; Selection and visibility belong to the caller. Reusing the field key
  ;; keeps the selection stable when the clear action appears.
  (define (search-field key name text change)
    (let ([field (tree:field 'query name text change)])
      (tree:size #f 56
        (if (string=? text "")
            (tree:row key 4 'center field)
            (tree:row key 4 'center field
              (tree:size 52 #f
                (tree:accessible-name (string-append "Clear " name)
                  (tree:button 'clear "×" (change "")))))))))

  (define (options who items value)
    (let ([seen (make-hashtable equal-hash equal?)])
      (unless (and (list? items)
                   (for-all
                     (lambda (item)
                       (and (pair? item)
                            (or (string? (car item)) (symbol? (car item)) (fixnum? (car item)))
                            (not (hashtable-contains? seen (car item)))
                            (string? (cdr item)) (positive? (string-length (cdr item)))
                            (begin (hashtable-set! seen (car item) (cdr item)) #t)))
                     items)
                   (hashtable-contains? seen value))
        (error who "expected unique (key . label) entries including the current key" value))
      (hashtable-ref seen value #f)))
  (define (dropdown key name items value expanded? toggle choose)
    (define label (options 'dropdown items value))
    (define trigger (tree:choice 'trigger name label expanded? toggle))
    (unless (procedure? choose) (error 'dropdown "expected an option message constructor"))
    (if expanded?
        (tree:size #f (+ 56 (min 260 (* 52 (length items))))
          (tree:column key 4 'center trigger
            (tree:enter-from 0 -6 'quick
              (tree:scroll-view 'options 'vertical
                (apply tree:column 'items 0 'center
                  (map (lambda (item)
                         (tree:selected (equal? (car item) value)
                           (tree:button (car item) (cdr item) (choose (car item)))))
                       items))))))
        (tree:size #f 52 (tree:column key 0 'center trigger))))

  ;; Calendar arithmetic uses civil dates. A skipped local midnight or a
  ;; change of time zone must not change the weekday or shorten a month.
  (define months '#("January" "February" "March" "April" "May" "June"
                    "July" "August" "September" "October" "November" "December"))
  (define days '#("Su" "Mo" "Tu" "We" "Th" "Fr" "Sa"))
  (define (between? n lo hi) (and (fixnum? n) (<= lo n hi)))
  (define (month-length y m)
    (case m
      [(4 6 9 11) 30]
      [(2) (if (and (zero? (mod y 4))
                    (or (positive? (mod y 100)) (zero? (mod y 400)))) 29 28)]
      [else 31]))
  (define (month-start y m)
    (let ([past (- y 1)])
      (mod (+ 1 (* 365 past) (div past 4) (- (div past 100)) (div past 400)
              (apply + (map (lambda (i) (month-length y (+ 1 i))) (iota (- m 1))))) 7)))
  (define (month-shift y m d delta)
    (let* ([index (+ (* 12 y) (- m 1) delta)] [year (div index 12)] [month (+ 1 (mod index 12))])
      (and (between? year 1 9999) (list year month (min d (month-length year month))))))
  (define date-picker
    (case-lambda
      [(key name value change) (date-picker key name value change 0)]
      [(key name value change first)
       (unless (and (string? name) (positive? (string-length name)) (procedure? change)
                    (between? first 0 6) (list? value) (= (length value) 3)
                    (between? (car value) 1 9999) (between? (cadr value) 1 12)
                    (between? (caddr value) 1 (month-length (car value) (cadr value))))
         (error 'date-picker "expected (year month day), change procedure and week start 0..6" value))
       (let* ([y (car value)] [m (cadr value)] [d (caddr value)]
              [month (vector-ref months (- m 1))] [limit (month-length y m)]
              [start (mod (- (month-start y m) first) 7)])
         (define (month-button id label glyph delta)
           (let ([next (month-shift y m d delta)])
             (tree:size 48 48
               (tree:accessible-name (string-append label " month")
                 (tree:type-style 'title (tree:disabled (not next) (tree:button id glyph (and next (change next)))))))))
         (define (cell week i)
           (let ([day (+ 1 (* week 7) i (- start))])
             (if (<= 1 day limit)
                 (tree:accessible-name (format "~a, ~a ~a, ~a" name month day y)
                   (tree:selected (= d day)
                     (tree:text-button i (number->string day) (change (list y m day)))))
                 (tree:spacer i))))
         (define (week-row week)
           (tree:size #f 48
             (apply tree:row week 0 'center (map (lambda (i) (cell week i)) (iota 7)))))
         (tree:size #f 386
           (apply tree:column key 3 'center
             (tree:size #f 48
               (tree:row 'head 2 'center
                 (month-button 'previous "Previous" "‹" -1)
                 (tree:label 'month (format "~a ~a" month y))
                 (month-button 'next "Next" "›" 1)))
             (tree:size #f 29
               (apply tree:row 'days 0 'center
                 (map (lambda (i)
                        (tree:type-style 'caption (tree:label i (vector-ref days (mod (+ i first) 7)))))
                      (iota 7))))
             (map week-row (iota 6)))))]))

  ;; Store minutes since midnight so changing one part leaves the other
  ;; untouched, including when moving through 00:00.
  (define (time-picker key name value change)
    (unless (and (string? name) (positive? (string-length name))
                 (between? value 0 1439) (procedure? change))
      (error 'time-picker "expected minutes since midnight in 0..1439 and a change procedure" value))
    (let ([hour (div value 60)] [minute (mod value 60)])
      (define (digits n) (if (< n 10) (format "0~a" n) (number->string n)))
      (tree:size #f 168
        (tree:column key 4 'center
          (tree:label 'time (string-append name "   " (digits hour) ":" (digits minute)))
          (tree:slider 'hour "Hour" hour 0 23 1 (lambda (h) (change (+ (* h 60) minute))))
          (tree:slider 'minute "Minute" minute 0 59 1 (lambda (m) (change (+ (* hour 60) m)))))))))
