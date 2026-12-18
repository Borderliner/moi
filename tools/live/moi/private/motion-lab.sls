;; The mounted tree keeps running its declared trajectories. Preview a
;; single scalar at the presentation boundary, so reset is lossless and
;; no application state, timers or other tracks need to be rewound.
(library (moi private motion-lab)
  (export mount! bounds channel playing? tick! clear! reset! command!)
  (import (chezscheme) (prefix (moi motion) m:) (moi private motion-data)
          (prefix (moi layout) l:) (prefix (moi json) json:))

  (define-record-type entry (fields node id key slot source read))
  (define-record-type preview (fields origin sample seconds curve paused?))
  (define catalogs (make-ephemeron-eq-hashtable))
  (define owner #f)
  (define selected #f)
  (define edit #f)
  ;; A reset during restart may be the last operation on the old tree.
  (define dirty (make-weak-eq-hashtable))
  (define (reset! tree)
    (when (eq? tree owner)
      (hashtable-set! dirty tree #t)
      (set! owner #f) (set! selected #f) (set! edit #f)))
  (define (clear! tree)
    (reset! tree)
    (hashtable-delete! catalogs tree))
  (define (catalog tree) (hashtable-ref catalogs tree '()))
  (define (slot-name slot)
    (if (symbol? slot) (string-append "channel:" (symbol->string slot))
        (list-ref '("x" "y" "width" "height") slot)))
  (define (initial t)
    (make-track (track-origin t) (track-speed t) (m:target t)
                (track-origin t) (track-speed t) 0.0 (track-curve t)))
  (define (segment from goal curve paused?)
    (let ([start (m:retarget from goal curve (m:velocity from))])
      (make-preview from start 0.0 curve paused?)))
  (define (replay p)
    (segment (preview-origin p) (m:target (preview-sample p)) (preview-curve p) #f))
  (define (advance p seconds pause?)
    (let ([t (m:advance (preview-sample p) seconds)])
      (make-preview (preview-origin p) t (+ (preview-seconds p) seconds) (preview-curve p) pause?)))

  ;; Retain just the last trajectory per mounted slot, even after the
  ;; solver discards its settled geometry. IDs survive ordinary rebuilds.
  (define (mount! tree reduced? nodes id key geometry channels destination)
    (define old (make-eqv-hashtable))
    (define entries '())
    (define replacement #f)
    (define (visit n)
      (define prior (hashtable-ref old (id n) '()))
      (define (add slot t read)
        (let* ([previous (assq slot prior)]
               [source (cond [(and t (m:moving? t)) t]
                             [(and previous (= (if t (m:target t) (list-ref (destination n) slot))
                                               (m:target (cdr previous))))
                              (cdr previous)]
                             [else #f])])
          (when source
            (let ([e (make-entry n (id n) (key n) slot source read)])
              (set! entries (cons e entries))
              (when (and (eq? tree owner) (= (id n) (entry-id selected)) (eqv? slot (entry-slot selected)))
                (set! replacement e))))))
      (when (or (geometry n) (pair? prior))
        (do ([i 0 (+ i 1)]) ((= i 4))
          (let ([get (lambda () (and (geometry n) (list-ref (geometry n) i)))])
            (add i (get) get))))
      (for-each
        (lambda (pair)
          (let ([name (car pair)])
            (add name (cdr pair) (lambda () (cdr (assq name (channels n)))))))
        (channels n)))
    (unless reduced?
      (for-each
        (lambda (e)
          (let ([k (entry-id e)])
            (hashtable-set! old k (cons (cons (entry-slot e) (entry-source e)) (hashtable-ref old k '())))))
        (catalog tree))
      (for-each visit nodes)
      (hashtable-set! catalogs tree (reverse entries))
      (when (eq? tree owner)
        (if (not replacement) (reset! tree)
            (let ([goal (m:target (entry-source replacement))])
              ;; If the app reverses while tuning, continue from the
              ;; displayed position and velocity rather than its hidden sample.
              (when (and edit (not (= goal (m:target (entry-source selected)))))
                (set! edit (segment (preview-sample edit) goal (preview-curve edit) (preview-paused? edit))))
              (set! selected replacement))))))

  (define (project? n) (and edit (eq? n (entry-node selected))))
  (define (bounds n b)
    (if (and (project? n) (number? (entry-slot selected)))
        (let ([x (m:value (preview-sample edit))])
          (define (part i get) (if (= i (entry-slot selected)) x (get b)))
          (l:bounds (part 0 l:x) (part 1 l:y) (max 0 (part 2 l:width)) (max 0 (part 3 l:height))))
        b))
  (define (channel n name value)
    (if (and (project? n) (eq? name (entry-slot selected))) (m:value (preview-sample edit)) value))
  (define (playing? tree)
    (and (eq? tree owner) edit (not (preview-paused? edit)) (m:moving? (preview-sample edit))))
  (define (tick! tree dt)
    (cond
      ;; The first draw after a command may include a long idle interval.
      [(hashtable-contains? dirty tree) (hashtable-delete! dirty tree) #t]
      [(playing? tree) (set! edit (advance edit dt #f)) #t]
      [else #f]))

  (define (curve-source curve)
    (if (curve-damping curve)
        (format "(motion/spring ~a ~a)" (/ (curve-rate curve) (* 2 (acos -1.0))) (curve-damping curve))
        (format "(motion/tween ~a '~a)" (curve-rate curve) (curve-kind curve))))
  (define (snapshot e)
    (if (and (eq? selected e) edit) edit
        (let* ([start (initial (entry-source e))]
               [t (or ((entry-read e)) (m:finish start))])
          (make-preview start t (track-elapsed t) (track-curve start) #f))))
  (define (command! tree reduced? component request)
    (define (owner-name e) (or (component (entry-node e)) ""))
    (define (describe e)
      (let* ([p (snapshot e)] [t (preview-sample p)])
        (json:object (cons "id" (entry-id e)) (cons "component" (owner-name e))
          (cons "key" (format "~a" (entry-key e))) (cons "slot" (slot-name (entry-slot e)))
          (cons "selected" (eq? selected e)) (cons "paused" (preview-paused? p))
          (cons "moving" (m:moving? t)) (cons "value" (m:value t)) (cons "target" (m:target t))
          (cons "velocity" (m:velocity t)) (cons "seconds" (preview-seconds p))
          (cons "curve" (curve-source (preview-curve p))))))
    (define (choose args)
      (let* ([scope (and (= 3 (length args)) (car args))]
             [key (if scope (cadr args) (car args))] [slot (if scope (caddr args) (cadr args))]
             [by-id? (and (> (string-length key) 1) (char=? (string-ref key 0) #\#)
                          (for-all char-numeric? (cdr (string->list key))))]
             [hits (filter
                     (lambda (e)
                       (and (or (not scope) (equal? scope (owner-name e)))
                            (equal? key (if by-id? (format "#~a" (entry-id e)) (format "~a" (entry-key e))))
                            (or (equal? slot (slot-name (entry-slot e)))
                                (and (symbol? (entry-slot e)) (equal? slot (symbol->string (entry-slot e)))))))
                     (catalog tree))])
        (unless (= (length hits) 1)
          (error 'motion (if (null? hits) "No matching mounted animation. List tracks with ,motion."
                             "Ambiguous selection. Use #ID and the full slot name.")))
        (unless (eq? selected (car hits))
          (when owner (reset! owner))
          (set! owner tree)
          (set! selected (car hits)))))
    (unless (and tree (vector? request) (for-all string? (vector->list request)))
      (error 'motion "Expected a mounted view and motion command."))
    (let* ([words (vector->list request)] [op (if (null? words) "list" (car words))]
           [args (if (null? words) '() (cdr words))])
      (define (arity . ns)
        (unless (memv (length args) ns) (error 'motion "Wrong number of arguments" op)))
      (define (number s)
        (let ([x (string->number s)])
          (unless (and (real? x) (finite? (inexact x)) (<= (abs x) 1e12))
            (error 'motion "Expected a finite number within ±1e12" s))
          (inexact x)))
      (define (change p)
        (define (tune curve)
          (let ([next (segment (preview-sample p) (m:target (preview-sample p)) curve (preview-paused? p))])
            (make-preview (preview-origin p) (preview-sample next) 0.0 curve (preview-paused? p))))
        (case (string->symbol op)
          [(pause resume)
           (arity 0)
           (make-preview (preview-origin p) (preview-sample p) (preview-seconds p)
                         (preview-curve p) (equal? op "pause"))]
          [(step scrub)
           (arity 1)
           (let ([seconds (number (car args))])
             (unless (<= 0 seconds 86400) (error 'motion "Use 0–86400 seconds."))
             (advance (if (equal? op "step") p (replay p)) seconds #t))]
          [(replay) (arity 0) (replay p)]
          [(target) (arity 1) (segment (preview-sample p) (number (car args)) (preview-curve p) (preview-paused? p))]
          [(spring) (arity 2) (tune (m:spring (number (car args)) (number (cadr args))))]
          [(tween)
           (arity 2)
           (let ([duration (number (car args))])
             (unless (or (zero? duration) (>= duration 1e-6)) (error 'motion "Use zero or at least .000001 seconds."))
             (tune (m:tween duration (string->symbol (cadr args)))))]
          [else (error 'motion "Use list, select, show, pause, step, scrub, replay, resume, target, spring, tween, copy or reset.")]))
      (cond
        [(equal? op "list") (arity 0)]
        [(equal? op "reset") (arity 0) (reset! tree)]
        [reduced? (error 'motion "Reduced motion is active.")]
        [(equal? op "select") (arity 2 3) (choose args)]
        [(not (eq? tree owner)) (error 'motion "Select an animation first with ,motion select [COMPONENT] KEY SLOT.")]
        [(member op '("copy" "show")) (arity 0)]
        [else (set! edit (change (snapshot selected))) (hashtable-set! dirty tree #t)])
      (json:stringify
        (json:object (cons "reduced" reduced?)
                     (cons "tracks" (list->vector (map describe
                       (cond [(equal? op "list") (catalog tree)] [(equal? op "reset") '()] [else (list selected)])))))))))
