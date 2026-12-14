(library (moi private changes)
  (export wrote! rebuilt! changed! take! clear!)
  (import (chezscheme) (prefix (moi json) json:))
  ;; No model, payload, closure or cell can escape a notification. Cap
  ;; detail per interval even if the application never requests a redraw.
  (define pending '())
  (define count 0)
  (define (clear!) (set! pending '()) (set! count 0))
  (define (take!)
    (let ([events (list->vector (reverse pending))])
      (clear!)
      events))
  (define-syntax note!
    (syntax-rules ()
      [(_ entry)
       (when (<= count 64)
         (set! pending
           (cons (if (= count 64) (json:object (cons "kind" "truncated")) entry) pending))
         (set! count (+ count 1)))]))
  (define (label name)
    (let ([s (if name (format "~a" name) "")])
      (substring s 0 (min 128 (string-length s)))))
  (define (wrote! enabled? id name version)
    (when enabled?
      (note! (json:object (cons "kind" "write") (cons "id" id)
               (cons "name" (label name)) (cons "version" version)))))
  (define (rebuilt! enabled? id name runs inputs cell-id version)
    ;; Compare the previous subscription versions before the new input
    ;; list replaces them. A branch switch can drop the triggering edge.
    (define (changed-inputs)
      (let loop ([xs inputs] [ids '()] [left 64])
        (cond [(or (null? xs) (zero? left)) (list->vector (reverse ids))]
              [(= (cdar xs) (version (caar xs))) (loop (cdr xs) ids left)]
              [else (loop (cdr xs) (cons (cell-id (caar xs)) ids) (- left 1))])))
    (when enabled?
      (note! (json:object (cons "kind" (if (zero? runs) "build" "rebuild"))
               (cons "id" id) (cons "name" (label name)) (cons "inputs" (changed-inputs))))))
  (define (changed! model next event)
    (define (fields)
      (if (and (record? model) (record? next) (eq? (record-rtd model) (record-rtd next)))
          (let* ([rtd (record-rtd model)] [names (record-type-field-names rtd)])
            (list->vector
              (filter values (map
                (lambda (i)
                  (let ([get (record-accessor rtd i)])
                    (and (not (eqv? (get model) (get next))) (label (vector-ref names i)))))
                (iota (min 64 (vector-length names)))))))
          '#()))
    (unless (eq? next model)
      (note! (json:object (cons "kind" "model") (cons "event" (label (car event)))
               (cons "fields" (fields)))))))
