;; Loaded only by the development host. All expressions run on the SDL
;; thread between frames, against the same objects the application is using.
(library (moi private console)
  (export observe! inspect-tree evaluate reset-console!)
  (import (chezscheme) (prefix (moi ui tree) ui:) (prefix (moi layout) l:))
  (define tree #f)
  (define bindings #f)
  (define (observe! current) (set! tree current))
  (define (reset-console!) (set! bindings #f) (set! tree #f))
  (define (bounds node)
    (let ([b (ui:node-bounds node)])
      (list (l:x b) (l:y b) (l:width b) (l:height b))))
  (define (flags node)
    (append (if (eq? node (ui:focused tree)) '(focused) '())
            (if (ui:node-enabled? node) '() '(disabled))
            (if (ui:node-selected? node) '(selected) '())
            (if (eq? node (ui:pressed tree)) '(pressed) '())))
  (define (root) (and tree (pair? (ui:nodes tree)) (car (ui:nodes tree))))
  (define (ui-tree)
    (define (describe node)
      `((id . ,(ui:node-id node)) (key . ,(ui:node-key node))
        (role . ,(ui:node-role node)) (name . ,(ui:node-name node))
        (bounds . ,(bounds node)) (flags . ,(flags node))
        (children . ,(map describe (ui:node-children node)))))
    (and (root) (describe (root))))
  (define (inspect-tree)
    (define (walk node depth)
      (display (make-string (* 2 depth) #\space))
      (printf "#~a ~a ~s ~s [~{~a~^ ~}]~{ ~a~}~%"
        (ui:node-id node) (ui:node-role node) (ui:node-key node)
        (ui:node-name node) (bounds node) (flags node))
      (for-each (lambda (child) (walk child (+ depth 1))) (ui:node-children node)))
    (if (root)
        (with-output-to-string (lambda () (walk (root) 0)))
        "No mounted UI tree."))
  (define (incomplete? e)
    (let* ([text (with-output-to-string (lambda () (display-condition e)))]
           [needle "unexpected end-of-file"]
           [n (string-length needle)])
      (let loop ([i 0])
        (and (<= (+ i n) (string-length text))
             (or (string=? (substring text i (+ i n)) needle) (loop (+ i 1)))))))
  (define (evaluate input model send!)
    ;; Read all forms before running any. An unfinished multiline submission
    ;; must never re-run a previous dispatch or other side effect.
    (define forms
      (guard (e [(incomplete? e) #f])
        (let loop ([acc '()])
          (let ([form (read input)])
            (if (eof-object? form) (reverse acc) (loop (cons form acc)))))))
    (if (not forms)
        "Incomplete"
        (let ([out (open-output-string)])
          (unless bindings
            (set! bindings (copy-environment (environment '(chezscheme)) #t)))
          (define-top-level-value 'model model bindings)
          (define-top-level-value 'dispatch! send! bindings)
          (define-top-level-value 'ui-tree ui-tree bindings)
          (parameterize ([current-output-port out] [current-error-port out]
                         [current-input-port (open-input-string "")] [print-graph #t])
            (for-each
              (lambda (form)
                (call-with-values (lambda () (eval form bindings))
                  (lambda results
                    (for-each
                      (lambda (x) (unless (eq? x (void)) (write x) (newline)))
                      results))))
              forms))
          (string-append "Result: " (get-output-string out))))))
