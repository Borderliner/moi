(library (moi private editor)
  (export make-editor sync! reject-pending! cursor anchor composition selection selected-text
          select! command! display-text displayed-index secret? multiline? value)
  (import (chezscheme) (moi text))

  ;; Interaction belongs to the mounted field. The model still owns its
  ;; value. An external replacement invalidates history on the next sync.
  (define-record-type (editor make-state editor?)
    (fields (mutable value) (mutable cursor) (mutable anchor) (mutable composition)
            (mutable pending) (mutable past) (mutable future) (mutable secret?) (mutable multiline?)))
  (define cursor editor-cursor)
  (define anchor editor-anchor)
  (define composition editor-composition)
  (define secret? editor-secret?)
  (define multiline? editor-multiline?)
  (define value editor-value)
  (define (make-editor) (make-state "" 0 0 "" #f '() '() #f #f))
  (define (snap text i)
    (if (zero? i) 0 (next-grapheme text (- i 1))))
  (define (select! e a b)
    (let ([s (value e)])
      (unless (and (fixnum? a) (fixnum? b) (<= 0 a (string-length s)) (<= 0 b (string-length s)))
        (error 'select! "invalid selection" a b))
      (editor-anchor-set! e (snap s a))
      (editor-cursor-set! e (snap s b))
      (editor-composition-set! e "")
      #f))
  ;; Keep just the pre-edit state until the next model is presented.
  ;; This covers undo/redo too and never puts a password into history.
  (define (propose! e)
    (editor-pending-set! e
      (vector (value e) (anchor e) (cursor e) (editor-past e) (editor-future e))))
  (define (reject-pending! e)
    (let ([p (editor-pending e)])
      (when p
        (editor-pending-set! e #f)
        (editor-value-set! e (vector-ref p 0))
        (editor-past-set! e (vector-ref p 3))
        (editor-future-set! e (vector-ref p 4))
        (select! e (vector-ref p 1) (vector-ref p 2)))))
  (define (sync! e text hidden? multi? new?)
    (let ([p (editor-pending e)])
      (when p
        (if (and (not new?) (string=? text (vector-ref p 0)))
            (reject-pending! e)
            (editor-pending-set! e #f))))
    (when (or new? (not (string=? text (value e)))
              (not (eq? hidden? (secret? e))) (not (eq? multi? (multiline? e))))
      (editor-secret?-set! e hidden?)
      (editor-multiline?-set! e multi?)
      (editor-past-set! e '())
      (editor-future-set! e '())
      (editor-value-set! e text)
      (let ([p (if new? (string-length text) (min (cursor e) (string-length text)))])
        (select! e p p))))
  (define (selection e) (cons (min (anchor e) (cursor e)) (max (anchor e) (cursor e))))
  (define (selected-text e)
    (let ([r (selection e)])
      (and (not (secret? e)) (< (car r) (cdr r)) (substring (value e) (car r) (cdr r)))))
  (define (display-text e)
    (let* ([text (value e)] [r (selection e)] [ime (composition e)]
           [s (if (zero? (string-length ime)) text
                  (string-append (substring text 0 (car r)) ime
                                 (substring text (cdr r) (string-length text))))])
      (if (secret? e) (make-string (grapheme-count s) #\•) s)))
  (define (displayed-index e i)
    (if (secret? e) (grapheme-count (substring (value e) 0 i)) i))

  (define (snapshot e) (vector (value e) (anchor e) (cursor e)))
  (define (remember e stack)
    ;; Bound both snapshot count and retained code points. Passwords never
    ;; enter history or participate in clipboard reads of the selection.
    (if (secret? e) '()
        (let loop ([xs (cons (snapshot e) stack)] [count 64] [budget 262144])
          (if (or (null? xs) (zero? count)) '()
              (let ([left (- budget (string-length (vector-ref (car xs) 0)))])
                (if (< left 0) '() (cons (car xs) (loop (cdr xs) (- count 1) left))))))))
  (define (restore! e redo?)
    (let ([stack ((if redo? editor-future editor-past) e)])
      (and (pair? stack)
           (let* ([frame (car stack)] [s (vector-ref frame 0)])
             (propose! e)
             (if redo?
                 (begin (editor-past-set! e (remember e (editor-past e)))
                        (editor-future-set! e (cdr stack)))
                 (begin (editor-future-set! e (remember e (editor-future e)))
                        (editor-past-set! e (cdr stack))))
             (editor-value-set! e s)
             (select! e (vector-ref frame 1) (vector-ref frame 2))
             s))))
  (define (normalize text multi?)
    (let ([out (open-output-string)])
      (do ([i 0 (+ i 1)]) ((= i (string-length text)) (get-output-string out))
        (let ([c (string-ref text i)])
          (cond
            [(char=? c #\return)
             (when multi? (write-char #\newline out))]
            [(char=? c #\newline)
             (when (and multi? (or (zero? i) (not (char=? (string-ref text (- i 1)) #\return))))
               (write-char c out))]
            [(char=? c #\tab) (write-char #\space out)]
            [(and (char>=? c #\space) (not (eq? (char-general-category c) 'Cc)))
             (write-char c out)])))))
  (define (replace! e a b insert)
    (let* ([s (value e)] [next (string-append (substring s 0 a) insert (substring s b (string-length s)))]
           [p (+ a (string-length insert))])
      (if (string=? next s) (select! e p p)
          (begin
            (propose! e)
            (editor-past-set! e (remember e (editor-past e)))
            (editor-future-set! e '())
            (editor-value-set! e next)
            (select! e p p)
            next))))
  (define (line-edge s p forward?)
    (let loop ([i p])
      (cond [forward?
             (if (or (= i (string-length s)) (char=? (string-ref s i) #\newline)) i
                 (loop (+ i 1)))]
            [else (if (or (zero? i) (char=? (string-ref s (- i 1)) #\newline)) i
                      (loop (- i 1)))])))
  (define (vertical s p down?)
    (let* ([start (line-edge s p #f)] [end (line-edge s p #t)] [column (- p start)])
      (cond
        [(and down? (< end (string-length s)))
         (min (+ end 1 column) (line-edge s (+ end 1) #t))]
        [(and (not down?) (> start 0)) (min (- start 1) (+ (line-edge s (- start 1) #f) column))]
        [else p])))

  ;; Movement can be supplied by a shaped line layout. Headless callers
  ;; use logical lines and the direction of their first strong character.
  (define (command! e key payload extend?)
    (define s (value e))
    (define p (cursor e))
    (define range (selection e))
    (define a (car range))
    (define b (cdr range))
    (define (move! at) (select! e (if extend? (anchor e) at) at))
    (case key
      [(select-all) (select! e 0 (string-length s))]
      [(place) (move! payload)]
      [(left right)
       (let* ([direction (text-direction (substring s (line-edge s p #f) (line-edge s p #t)))]
              [forward? (eq? (eq? key 'left) (eq? direction 'rtl))])
         (move! (if (and (< a b) (not extend?)) (if forward? b a)
                    ((if forward? next-grapheme previous-grapheme) s p))))]
      [(home end) (move! (line-edge s p (eq? key 'end)))]
      [(up down) (move! (vertical s p (eq? key 'down)))]
      [(undo redo) (restore! e (eq? key 'redo))]
      [(compose) (editor-composition-set! e (normalize payload (multiline? e))) #f]
      [(text paste)
       (editor-composition-set! e "")
       (let ([insert (and payload (normalize payload (multiline? e)))])
         (and insert (positive? (string-length insert)) (replace! e a b insert)))]
      [(enter) (and (multiline? e) (replace! e a b "\n"))]
      [(cut) (and (selected-text e) (replace! e a b ""))]
      [(backspace delete)
       (cond [(< a b) (replace! e a b "")]
             [(eq? key 'backspace) (replace! e (previous-grapheme s p) p "")]
             [else (replace! e p (next-grapheme s p) "")])]
      [else #f])))
