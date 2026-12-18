;; Loaded only by the development host. All expressions run on the SDL
;; thread between frames, against the same objects the application is using.
(library (moi private console)
  (export observe! inspect-tree evaluate reset-console! pick! reset-inspector! capture? pick-event! sync-capture! paint!
          motion-time set-speed! preview! reset-preview! visual-snapshot selected-source motion-command reset-motion!)
  (import (chezscheme) (moi private braces) (prefix (moi private regions) region:) (prefix (moi private trace) trace:) (moi private instrument) (prefix (moi theme) t:) (prefix (moi canvas) c:) (prefix (moi json) json:)
          (prefix (moi reactive) r:) (prefix (moi view tree) tree:) (prefix (moi layout) l:)
          (prefix (moi private motion-lab) lab:))
  (define tree #f)
  (include "scheme/moi/private/vocabulary.ss")
  (define raw-bindings #f)
  (define app-bindings #f)
  (define view #f)
  (define (observe! current view-cell) (set! tree current) (set! view view-cell))
  (include "tools/live/picker.ss")
  (define (motion-command request)
    (lab:command! tree (and tree (tree:reduced-motion? tree))
      (lambda (n) (site-component (node-sites n))) request))
  (define (reset-motion!) (when tree (lab:clear! tree)))
  (include "tools/live/preview.ss")
  (define (reset-console!) (trace:reset-activity!) (reset-motion!) (reset-inspector!) (set! raw-bindings #f) (set! app-bindings #f) (observe! #f #f))

  ;; Follow only mounted readers. Inspection must not evaluate user code
  ;; or include stored values in the report.
  (define (ui-graph)
    (let ([seen (make-eq-hashtable)] [entries '()])
      (define (visit c)
        (unless (hashtable-contains? seen c)
          (hashtable-set! seen c #t)
          (set! entries (cons (r:describe c) entries))
          (for-each visit (r:dependencies c))))
      (when view
        (visit view)
        (for-each visit (tree:component-cells tree)))
      (list-sort (lambda (a b) (< (cdr (assq 'id a)) (cdr (assq 'id b)))) entries)))
  (define (print-ui-graph)
    (display "Reactive dependencies (cumulative build time)\n")
    (for-each
      (lambda (entry)
        (define (field name) (cdr (assq name entry)))
        (printf "  @~a ~a ~s runs=~a time=~aus inputs=~s~%"
          (field 'id) (field 'kind) (field 'name) (field 'runs)
          (field 'microseconds) (field 'dependencies)))
      (ui-graph)))
  (define (bounds node)
    (let ([b (tree:node-bounds node)])
      (list (l:x b) (l:y b) (l:width b) (l:height b))))
  (define (flags node)
    (append (if (eq? node (tree:focused tree)) '(focused) '())
            (if (tree:node-enabled? node) '() '(disabled))
            (if (tree:node-selected? node) '(selected) '())
            (if (eq? node (tree:pressed tree)) '(pressed) '())))
  (define (root) (and tree (pair? (tree:nodes tree)) (car (tree:nodes tree))))
  (define (ui-tree)
    (define (describe node)
      `((id . ,(tree:node-id node)) (key . ,(tree:node-key node))
        (automatic-key? . ,(automatic-key? (tree:node-key node)))
        (role . ,(tree:node-role node)) (name . ,(tree:node-name node))
        (bounds . ,(bounds node)) (flags . ,(flags node))
        (children . ,(map describe (tree:node-children node)))))
    (and (root) (describe (root))))
  (define (inspect-tree)
    (define (walk node depth)
      (display (make-string (* 2 depth) #\space))
      (printf "#~a ~a ~a ~s [~{~a~^ ~}]~{ ~a~}~%"
        (tree:node-id node) (tree:node-role node) (key-label (tree:node-key node))
        (tree:node-name node) (bounds node) (flags node))
      (for-each (lambda (child) (walk child (+ depth 1))) (tree:node-children node)))
    (if (root)
        (with-output-to-string (lambda ()
          (walk (root) 0)
          (let* ([n (selected-node)] [sites (if n (node-sites n) '())])
            (when n
              (printf "Picked #~a ~a [~a]~%" selection (or (site-component sites) (tree:node-role n)) (key-label (tree:node-key n)))
              (when selected-region (printf "  Region ~a~%" selected-region))
              (for-each (lambda (s)
                          (printf "  ~a ~a  ~a:~a:~a~%" (list-ref s 3) (list-ref s 4) (car s) (cadr s) (caddr s)))
                        (filter values (append sites (list (painter-site n) (region-location (picked-region n))))))))
          (print-ui-graph)))
        "No mounted UI tree."))
  (define (incomplete? e)
    (let* ([text (with-output-to-string (lambda () (display-condition e)))]
           [needle "unexpected end-of-file"]
           [n (string-length needle)])
      (let loop ([i 0])
        (and (<= (+ i n) (string-length text))
             (or (string=? (substring text i (+ i n)) needle) (loop (+ i 1)))))))
  (define (evaluate input model send! application?)
    ;; Read all forms before running any. An unfinished multiline submission
    ;; must never re-run a previous dispatch or other side effect.
    (define forms
      (guard (e [(incomplete? e) #f])
        (let loop ([acc '()])
          (let ([form (read input)])
            (if (eof-object? form) (reverse acc) (loop (cons form acc)))))))
    (if (not forms)
        "Incomplete"
        (let ([out (open-output-string)]
              [bindings
               (if application?
                   (or app-bindings
                       (let ([env (copy-environment (apply environment application-prelude) #t)])
                         (set! app-bindings env) env))
                   (or raw-bindings
                       (let ([env (copy-environment (environment '(chezscheme)) #t)])
                         (set! raw-bindings env) env)))])
          (define (expression form)
            (cond
              [(not application?) form]
              [(and (pair? form) (eq? (car form) 'import))
               (cons 'import (application-imports "<repl>" (cdr form)))]
              [else `(moi-form ,(group-patterns form))]))
          (define-top-level-value 'model model bindings)
          (define-top-level-value 'dispatch! send! bindings)
          (define-top-level-value 'ui-tree ui-tree bindings)
          (define-top-level-value 'ui-graph ui-graph bindings)
          (parameterize ([current-output-port out] [current-error-port out]
                         [current-input-port (open-input-string "")] [print-graph #t])
            (for-each
              (lambda (form)
                (call-with-values (lambda () (eval (expression form) bindings))
                  (lambda results
                    (for-each
                      (lambda (x) (unless (eq? x (void)) (write x) (newline)))
                      results))))
              forms))
          (string-append "Result: " (get-output-string out))))))
