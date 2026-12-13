(import (chezscheme) (prefix (moi ui) ui:) (prefix (moi theme) t:)
        (prefix (moi reactive) r:))

(define dark? (r:signal #f 'dark))
(define pages (r:signal 8 'pages))
(define minutes (r:signal 15 'minutes))
(define (amount mode) (if (eq? mode 'pages) pages minutes))
(define (goal mode) (if (eq? mode 'pages) 30 60))

(define (update mode event)
  (case (car event)
    [(theme) (r:update! dark? not) mode]
    [(unit) (cadr event)]
    [(amount) (r:set-value! (amount mode) (cadr event)) mode]
    [(more) (r:update! (amount mode) (lambda (n) (min (goal mode) (+ 1 n)))) mode]
    [else mode]))

(define (view mode)
  (define night? (r:get dark?))
  (define p? (eq? mode 'pages))
  (ui:system-bars! (not night?) (not night?))
  (ui:themed (if night? t:night t:day)
    (ui:scroll-view 'scroll 'vertical
      (ui:inset 'margin 18
        (ui:column 'main 12 'center
          (ui:type-style 'display (ui:label 'title "Reading log"))
          (ui:switch 'theme "Dark theme" night? '(theme))
          (ui:row 'units 6 'center
            (ui:radio 'pages "Pages" p? '(unit pages) 'units)
            (ui:radio 'minutes "Minutes" (not p?) '(unit minutes) 'units))
          (ui:memo 'reader mode
            (lambda ()
              (let ([n (r:get (amount mode))] [max-n (goal mode)])
                (ui:column 'metrics 10 'center
                  (ui:type-style 'title (ui:label 'summary (format "~a of ~a ~a" n max-n mode)))
                  (ui:slider 'read "Read today" n 0 max-n 1 (lambda (value) (list 'amount value)))
                  (ui:progress-bar 'goal "Daily goal" (/ n max-n))
                  (ui:disabled (= n max-n)
                    (ui:selected #t (ui:button 'more (if p? "Add a page" "Add a minute") '(more)))))))))))))

(ui:run 'pages update view)
