(library (moi navigation)
  (export screen screen? name argument state id
          start navigation? current active-tab tab-names screens can-go-back?
          push replace back select-tab reset-tab set-state
          handle gesture progress transition departing snapshot restore link-parts)
  (import (chezscheme))

  ;; Each tab stores its top screen first. The model owns all durable
  ;; state. A screen identity belongs to a visit, not to the route name.
  (define-record-type (page make-page screen?) (fields id name argument state))
  (define id page-id)
  (define name page-name)
  (define argument page-argument)
  (define state page-state)
  (define screen
    (case-lambda
      [(name) (screen name #f)]
      [(name arg) (screen name arg #f)]
      [(name arg state)
       (unless (symbol? name) (error 'screen "expected a symbolic route name" name))
       (make-page #f name arg state)]))
  (define-record-type (navigation make-nav navigation?)
    (fields tabs active serial progress transition departing))
  (define active-tab navigation-active)
  (define progress navigation-progress)
  (define transition navigation-transition)
  (define departing navigation-departing)
  (define (tab-names nav) (map car (navigation-tabs nav)))
  (define (screens nav) (cdr (assq (active-tab nav) (navigation-tabs nav))))
  (define (current nav) (car (screens nav)))
  (define (identify s serial)
    (unless (screen? s) (error 'navigation "expected a screen" s))
    (make-page serial (name s) (argument s) (state s)))
  (define (start first . others)
    (let loop ([xs (cons first others)] [tabs '()] [serial 0])
      (if (null? xs) (make-nav (reverse tabs) (name first) serial 0 'initial #f)
          (let* ([s (identify (car xs) (+ serial 1))] [tab (name s)])
            (when (assq tab tabs) (error 'start "duplicate tab" tab))
            (loop (cdr xs) (cons (list tab s) tabs) (+ serial 1))))))
  (define (change nav entries serial movement)
    (let ([key (active-tab nav)])
      (make-nav (map (lambda (tab) (if (eq? (car tab) key) (cons key entries) tab))
                     (navigation-tabs nav))
                key serial 0 movement
                (and (memq movement '(push back replace cancel))
                     (if (eq? movement 'cancel) (cadr entries) (current nav))))))
  (define (push nav s)
    (let ([serial (+ 1 (navigation-serial nav))])
      (change nav (cons (identify s serial) (screens nav)) serial 'push)))
  (define (replace nav s)
    (let ([serial (+ 1 (navigation-serial nav))])
      (change nav (cons (identify s serial) (cdr (screens nav))) serial 'replace)))
  (define (set-state nav value)
    (let ([s (current nav)])
      (if (eq? value (state s)) nav
          (change nav (cons (make-page (id s) (name s) (argument s) value) (cdr (screens nav)))
                  (navigation-serial nav) 'stay))))
  (define (select-tab nav key)
    (let ([tabs (navigation-tabs nav)])
      (unless (assq key tabs) (error 'select-tab "unknown tab" key))
      (if (eq? key (active-tab nav)) nav
          (make-nav tabs key (navigation-serial nav) 0 'tab (current nav)))))
  (define (reset-tab nav)
    (let ([xs (screens nav)])
      (if (null? (cdr xs)) nav
          (change nav (last-pair xs) (navigation-serial nav) 'back))))
  (define (can-go-back? nav)
    (or (pair? (cdr (screens nav))) (not (eq? (active-tab nav) (caar (navigation-tabs nav))))))
  (define (back nav)
    (let ([xs (screens nav)])
      (if (pair? (cdr xs))
          (change nav (cdr xs) (navigation-serial nav) 'back)
          (select-tab nav (caar (navigation-tabs nav))))))

  ;; The host sends normalized distance in [0,1] and a visit ID so a
  ;; stale release cannot pop a screen pushed during a drag.
  (define (handle nav event)
    (if (and (list? event) (= 4 (length event)) (eq? 'navigation (car event))
             (eqv? (cadr event) (id (current nav))))
        (case (caddr event)
          [(back) (back nav)]
          [(tab) (select-tab nav (cadddr event))]
          [else (gesture nav event)])
        nav))
  (define (gesture nav event)
    (cond
      [(not (and (list? event) (= 4 (length event)) (eq? 'navigation (car event))
                 (eqv? (cadr event) (id (current nav))) (pair? (cdr (screens nav))))) nav]
      [else
       (let ([phase (caddr event)] [p (cadddr event)])
         (unless (and (real? p) (finite? p) (<= 0 p 1))
           (error 'gesture "invalid swipe progress" p))
         (case phase
           [(drag) (make-nav (navigation-tabs nav) (active-tab nav) (navigation-serial nav) p 'drag #f)]
           [(release cancel)
            (if (and (eq? 'release phase) (>= p 1/3)) (back nav)
                (change nav (screens nav) (navigation-serial nav) 'cancel))]
           [else nav]))]))

  ;; Persist plain data. Leave route validity (for example whether a
  ;; selected note still exists) to the application. Never restore drag
  ;; progress or reuse a stale runtime identity from a serialized file.
  (define (snapshot nav)
    (list 'moi-navigation 1 (active-tab nav)
      (map (lambda (tab)
             (cons (car tab)
               (map (lambda (s) (list (name s) (argument s) (state s))) (cdr tab))))
           (navigation-tabs nav))))
  (define (restore fallback data accept?)
    (call/1cc
      (lambda (reject)
        (define serial (navigation-serial fallback))
        (define (require x) (unless x (reject fallback)))
        (define (parse value)
          (require (and (list? value) (= (length value) 3) (symbol? (car value))))
          (let ([s (apply screen value)])
            (require (accept? s))
            (set! serial (+ 1 serial))
            (identify s serial)))
        (define (tab key entry)
          (require (and (list? entry) (pair? entry) (eq? key (car entry)) (pair? (cdr entry))))
          (cons key (map parse (cdr entry))))
        (require (and (list? data) (= (length data) 4)
                      (eq? 'moi-navigation (car data)) (eqv? 1 (cadr data))
                      (memq (caddr data) (tab-names fallback)) (list? (cadddr data))
                      (= (length (tab-names fallback)) (length (cadddr data)))))
        (let ([tabs (map tab (tab-names fallback) (cadddr data))])
          (make-nav tabs (caddr data) serial 0 'initial #f)))))

  ;; A deliberately small deep-link grammar. Keep user-supplied route
  ;; components as strings and require an explicit application match.
  (define (link-parts scheme uri)
    (define (allowed? c)
      (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)
          (memv c '(#\- #\_ #\. #\~))))
    (let* ([prefix (string-append scheme "://")] [n (string-length prefix)])
      (and (string? uri) (< n (string-length uri) 2049)
           (string=? prefix (substring uri 0 n))
           (let loop ([a n] [i n] [parts '()])
             (cond [(or (= i (string-length uri)) (char=? (string-ref uri i) #\/))
                    (let ([part (substring uri a i)])
                      (and (> i a) (not (member part '("." "..")))
                           (if (= i (string-length uri)) (reverse (cons part parts))
                               (loop (+ i 1) (+ i 1) (cons part parts)))))]
                   [(allowed? (string-ref uri i)) (loop a (+ i 1) parts)]
                   [else #f]))))))
