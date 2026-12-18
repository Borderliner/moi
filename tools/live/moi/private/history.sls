;; Development host only. Snapshots contain plain data, never continuations,
;; effect commands, event payloads, worker handles or application callbacks.
(library (moi private history)
  (export reset! record! rebase! command! paused? visible guard-send)
  (import (chezscheme) (prefix (moi json) json:))

  (define-record-type entry (fields id tag data changed cost))
  (define limit 0)
  (define excluded '())
  (define rows '())                         ; newest first
  (define total 0)
  (define serial 0)                         ; never reuse an evicted ID
  (define generation 0)
  (define selected #f)
  (define preview #f)
  (define reason "")
  (define hidden (gensym))
  (define (paused?) (and selected #t))
  (define (visible live) (if selected preview live))
  (define (guard-send send!)
    ;; An effect can retain dispatch! even after its originating queue is gone.
    (let ([born generation])
      (lambda (message) (and (= born generation) (send! message)))))
  (define (resume!) (set! selected #f) (set! preview #f))
  (define (empty!) (resume!) (set! rows '()) (set! total 0))
  (define (reset!)
    (empty!) (set! limit 0) (set! excluded '()) (set! reason ""))
  (define (clip s n)
    (if (> (string-length s) n) (string-append (substring s 0 n) "…") s))

  ;; Transparent records are encoded as a vector beginning with their RTD.
  ;; The input grammar excludes RTDs themselves. Preserve shared references
  ;; while copying mutable values both into and out of the history.
  (define (encoded? x)
    (and (vector? x) (positive? (vector-length x)) (record-type-descriptor? (vector-ref x 0))))
  (define (check-fields model names)
    (unless (or (null? names)
                (and (record? model)
                     (let ([fields (map symbol->string (vector->list (record-type-field-names (record-rtd model))))])
                       (for-all (lambda (name) (member name fields)) names))))
      (error 'history "Every exclusion must name a top-level record field.")))
  (define (snapshot value names)
    (define memo (make-eq-hashtable))
    (define cost 0)
    (define (charge n)
      (set! cost (+ cost n))
      (when (> cost 65536) (error 'history "Model exceeds the snapshot budget.")))
    (define (walk x depth)
      (charge 4)
      (when (> depth 128) (error 'history "Model is too deeply nested."))
      (cond
        [(or (null? x) (boolean? x) (char? x)) x]
        [(symbol? x) (charge (string-length (symbol->string x))) x]
        [(number? x)
         (unless (or (fixnum? x) (flonum? x)) (charge (string-length (number->string x)))) x]
        [(hashtable-ref memo x #f) =>
         (lambda (v) (if (eq? v memo) (error 'history "Cyclic model.") v))]
        [else
         (hashtable-set! memo x memo)
         (let* ([child (lambda (y) (walk y (+ depth 1)))]
                [v (cond
                     [(string? x) (charge (string-length x)) (string-copy x)]
                     [(bytevector? x) (charge (bytevector-length x)) (bytevector-copy x)]
                     [(pair? x) (cons (child (car x)) (walk (cdr x) depth))]
                     [(vector? x) (charge (vector-length x)) (vector-map child x)]
                     [(and (record? x) (not (record-type-descriptor? x))
                           (not (record-type-parent (record-rtd x))))
                      (let* ([type (record-rtd x)] [fields (record-type-field-names type)]
                             [n (vector-length fields)] [v (make-vector (+ n 1))])
                        (vector-set! v 0 type)
                        (do ([i 0 (+ i 1)]) ((= i n) v)
                          (vector-set! v (+ i 1)
                            (if (and (zero? depth) (member (symbol->string (vector-ref fields i)) names))
                                hidden
                                (child ((record-accessor type i) x))))))]
                     [else (error 'history "Model contains unsupported data.")])])
           (hashtable-set! memo x v)
           v)]))
    (check-fields value names)
    (let ([data (walk value 0)]) (values data cost)))

  (define (restore data live)
    (define memo (make-eq-hashtable))
    (define (walk x)
      (cond
        [(hashtable-ref memo x #f) => values]
        [else
         (let ([v
                 (cond
                   [(encoded? x)
                    (let* ([t (vector-ref x 0)]
                           [make (record-constructor (make-record-constructor-descriptor t #f #f))])
                      (apply make
                        (map (lambda (i)
                               (let ([field (vector-ref x (+ 1 i))])
                                 (if (eq? field hidden) ((record-accessor t i) live) (walk field))))
                             (iota (- (vector-length x) 1)))))]
                   [(vector? x) (vector-map walk x)]
                   [(pair? x) (cons (walk (car x)) (walk (cdr x)))]
                   [(string? x) (string-copy x)]
                   [(bytevector? x) (bytevector-copy x)]
                   [else x])])
           (hashtable-set! memo x v) v)]))
    (walk data))

  (define (difference before after)
    (cond
      [(and (encoded? after) (encoded? before) (eq? (vector-ref before 0) (vector-ref after 0)))
       (let ([fields (record-type-field-names (vector-ref after 0))])
         (list->vector
           (filter values
             (map (lambda (i)
                    (and (not (equal? (vector-ref before (+ i 1)) (vector-ref after (+ i 1))))
                         (symbol->string (vector-ref fields i))))
                  (iota (vector-length fields))))))]
      [(equal? before after) '#()]
      [else '#("model")]))
  (define (push! tag data cost)
    (define changed (if (null? rows) '#() (difference (entry-data (car rows)) data)))
    (set! serial (+ 1 serial))
    (set! rows (cons (make-entry serial (clip tag 80) data changed cost) rows))
    ;; Count and aggregate data limits are independent. A large model can
    ;; evict several older entries in a single update.
    (set! total (+ cost total))
    (when (or (> total 1048576) (> (length rows) limit))
      (let loop ([xs rows] [n 0] [sum 0])
        (if (or (= n limit) (null? xs) (> (+ sum (entry-cost (car xs))) 1048576))
            (begin (set! rows (list-head rows n)) (set! total sum))
            (loop (cdr xs) (+ n 1) (+ sum (entry-cost (car xs))))))))
  (define (record! tag model)
    (when (and (positive? limit) (not selected))
      (guard (e [else (reset!)
                  (set! reason "Recording stopped. Model unsupported or too large. Exclude fields or reduce the model.")])
        (let-values ([(data cost) (snapshot model excluded)])
          (push! (symbol->string tag) data cost)))))
  (define (rebase! model)
    (empty!)
    (record! 'reload model))

  ;; Bound output independently. Never invoke a record printer or walk an
  ;; excluded field when formatting a report.
  (define (describe data)
    (define left 256)
    (define (part x)
      (set! left (- left 1))
      (cond
        [(negative? left) '…]
        [(eq? x hidden) '<excluded>]
        [(encoded? x)
         (let ([t (vector-ref x 0)])
           (cons (record-type-name t)
             (map (lambda (i)
                    (list (vector-ref (record-type-field-names t) i) (part (vector-ref x (+ 1 i)))))
                  (iota (min 32 (- (vector-length x) 1))))))]
        [(pair? x) (cons (part (car x)) (part (cdr x)))]
        [(vector? x) (list->vector (map (lambda (i) (part (vector-ref x i)))
                                        (iota (min 32 (vector-length x)))))]
        [(bytevector? x) (format "<~a bytes>" (bytevector-length x))]
        [(string? x) (clip x 256)]
        [else x]))
    (clip (parameterize ([print-length 32] [print-level 12]) (format "~s" (part data))) 2048))

  (define (report)
    (define current (or selected (and (pair? rows) (car rows))))
    (define (summary row)
      (json:object (cons "id" (entry-id row)) (cons "event" (entry-tag row))
                   (cons "fields" (entry-changed row))))
    (json:stringify
      (json:object
        (cons "limit" limit) (cons "paused" (paused?)) (cons "reason" reason)
        (cons "selected" (and current (entry-id current)))
        (cons "model" (and current (describe (entry-data current))))
        (cons "entries" (list->vector (map summary (reverse rows)))))))

  (define (command! request live validate replace! abandon!)
    (define action (vector-ref request 0))
    (define (show! row)
      (unless row (error 'history "Snapshot unavailable or evicted. Check moi history."))
      (let ([candidate (restore (entry-data row) live)])
        (validate candidate)
        (set! selected row)
        (set! preview candidate)
        (replace! live)))
    (define (move! ordered)
      (let ([tail (memq (or selected (car rows)) ordered)])
        (show! (and (pair? (cdr tail)) (cadr tail)))))
    (cond
      [(equal? action "show") (void)]
      [(equal? action "clear") (reset!) (replace! live)]
      [(equal? action "record")
       (let ([n (vector-ref request 1)] [names (vector->list (vector-ref request 2))])
         (unless (and (fixnum? n) (<= 1 n 256))
           (error 'history "Choose a history size from 1 to 256."))
         (let-values ([(data cost) (snapshot live names)])
           (reset!) (set! limit n) (set! excluded names)
           (push! "baseline" data cost)
           (replace! live)))]
      [(null? rows) (error 'history "Recording is off. Start moi history --record 60 first.")]
      [(equal? action "pause") (show! (car rows))]
      [(equal? action "back") (move! rows)]
      [(equal? action "forward") (move! (reverse rows))]
      [(equal? action "rewind")
       (show! (find (lambda (row) (eqv? (entry-id row) (vector-ref request 1))) rows))]
      [(equal? action "resume") (resume!) (replace! live)]
      [(equal? action "branch")
       (unless selected (error 'history "Pause on a snapshot before branching."))
       (when (and (> (vector-length request) 1) (not (eqv? (entry-id selected) (vector-ref request 1))))
         (error 'history "Selection changed. Request code actions again."))
       (let ([candidate (restore (entry-data selected) live)])
         (validate candidate)
         (set! generation (+ generation 1))
         (abandon!)
         (set! rows (memq selected rows))
         (set! total (apply + (map entry-cost rows)))
         (resume!)
         (replace! candidate))]
      [else (error 'history "Unknown history operation.")])
    (report)))
