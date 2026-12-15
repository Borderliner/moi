;; Author help against the defining file and binding. A prefix, rename or
;; re-export changes the spelling at the cursor but keeps this identity.
(define-record-type guide (fields shapes summary result example))
(define core-guides (make-eq-hashtable))
(define (document-core! rows)
  (for-each
    (lambda (row)
      (when (hashtable-contains? core-guides (car row))
        (error 'document-core! "duplicate entry" (car row)))
      (hashtable-set! core-guides (car row) (apply make-guide (cdr row))))
    rows))
(define guides (make-hashtable string-hash string=?))
(define (document! file rows)
  (document-source! (path+ scheme-root (if file (string-append "moi/" file ".sls") "moi.sls")) rows))
(define (document-source! path rows)
  (let ([entries (hashtable-ref guides path '())])
    (for-each
      (lambda (row)
        (let* ([name (car row)] [shape (and (list? (cadr row)) (cadr row))]
               [args (if shape (cddr row) (cdr row))])
          (when (assq name entries) (error 'document! "duplicate entry" path name))
          (set! entries (cons (cons name (apply make-guide shape args)) entries))))
      rows)
    (hashtable-set! guides path entries)))
(define (origin d)
  (and d (decl-source d) (buffer-path (decl-source d))))
(define (guide-for d)
  (and d (if (decl-source d)
             (let ([entry (assq (decl-original d) (hashtable-ref guides (origin d) '()))])
               (and entry (cdr entry)))
             (hashtable-ref core-guides (decl-original d) #f))))

;; @ stands for the spelling at the call site. % qualifies sibling calls
;; in an example with the same import prefix.
(define (example-text name template)
  (define prefix
    (let loop ([i (string-length name)])
      (cond [(zero? i) ""]
            [(memv (string-ref name (- i 1)) '(#\/ #\:)) (substring name 0 i)]
            [else (loop (- i 1))])))
  (let ([out (open-output-string)])
    (string-for-each
      (lambda (c)
        (case c [(#\@) (display name out)] [(#\%) (display prefix out)] [else (write-char c out)]))
      template)
    (get-output-string out)))

(define view-file (path+ scheme-root "moi/ui.sls"))
(define (view-form d)
  (and d (equal? (origin d) view-file) (decl-original d)))
(define (view-options tag)
  (case tag
    [(row column) '(gap align key animate)]
    [(card) '(padding corner-radius finish key animate)]
    [(text) '(font-size font-weight color key animate)]
    [(button) '(disabled selected corner-radius key animate)]
    [(icon-button) '(name disabled selected corner-radius key animate)]
    [(checkbox) '(name disabled corner-radius key animate)]
    [(field) '(disabled corner-radius key animate)]
    [(component) '(disabled selected corner-radius key animate)]
    [(spacer) '(key animate)]
    [else '()]))
(define (required-options tag)
  (case tag
    [(button icon-button) '(on-click)]
    [(field) '(value on-change)]
    [(checkbox) '(checked on-change)]
    [(each) '(key)]
    [else '()]))
(define (property-info tag key)
  (and (or (memq key (view-options tag)) (memq key (required-options tag))
           (and (memq tag '(row column)) (eq? key 'options)))
       (case key
         [(key) '("id" "Use a stable symbol, string or exact integer unique among siblings." "(key task.id)")]
         [(animate) '("curve" "Animate layout changes with a motion token, curve or #f." "(animate :spring)")]
         [(font-size) '("size" "Set a numeric size from 1 to 1024 or a theme type token." "(font-size :title)")]
         [(font-weight) '("weight" "Choose :normal, :medium, :semibold or :bold." "(font-weight :medium)")]
         [(color) '("color" "Use a theme color, :primary for the accent or an RGB integer." "(color :primary)")]
         [(name) '("label" "Give the control a nonempty accessible string." "(name \"Favorite task\")")]
         [(disabled) '("flag" "Use #t to disable interaction and dim the control." "(disabled saving?)")]
         [(selected) '("flag" "Use a boolean from the model to show selection." "(selected favorite?)")]
         [(corner-radius) '("radius" "Use a nonnegative radius or a theme radius token." "(corner-radius :pill)")]
         [(checked) '("flag" "Supply the current boolean state from the model." "(checked task.completed?)")]
         [(on-click) '("message" "Send this event on activation. Pass a message such as a quoted list." "(on-click '(save))")]
         [(on-change)
          (if (eq? tag 'field)
              '("make-message" "Build an event from the proposed text. Return it to the update loop." "(on-change (fn [s] (list 'rename s)))")
              '("message" "Send this event when the checkbox is toggled. Update the boolean in the model." "(on-change '(toggle))"))]
         [(value) '("text" "Supply the field's current string from the model." "(value task.title)")]
         [(padding) '("space" "Set inner spacing in logical units or use a theme token. Defaults to :lg." "(padding 16)")]
         [(finish) '("style" "Choose :solid (default) or :glass." "(finish :glass)")]
         [(options) '("properties ..." "Place group properties before the children." "(options (gap :md) (align :start))")]
         [(gap) '("space" "Set spacing between children in logical units or use a token. Defaults to :sm." "(gap 12)")]
         [(align) '("alignment" "Align children across the layout axis. Use :start, :center or :end." "(align :center)")]
         [else #f])))

;; Property names have meaning only in their enclosing view, including
;; (options ...) in a row or column. Never register them as global bindings.
(define (property-at b forms)
  (let* ([token (nth forms 0)] [form (nth forms 1)] [key (head form)] [parent (nth forms 2)]
         [group? (eq? (head parent) 'options)]
         [owner (if group? (nth forms 3) parent)]
         [op (nth (children owner) 0)]
         [tag (and (eq? token (nth (children form) 0)) (id op)
                   (view-form (lookup (at-bindings b (start op)) (id op))))])
    (and tag
         (case tag
           [(row column)
            (if group? (and (not (eq? key 'options)) (eq? parent (nth (children owner) 1)))
                (and (eq? key 'options) (eq? form (nth (children owner) 1))))]
           [(each) (and (not group?) (eq? form (nth (children owner) 2)))]
           [(checkbox spacer) (not group?)]
           [else (and (not group?) (not (eq? form (nth (children owner) 1))))])
         (property-info tag key))))
(include "tools/editor/reference.ss")
(include "tools/editor/ui-help.ss")
(include "tools/editor/sdk-help.ss")
(include "tools/editor/services-help.ss")
(include "tools/editor/package-help.ss")
(include "tools/editor/canvas-help.ss")
(include "tools/editor/chez-help.ss")

;; Only inspect libraries already present in the host. Never load a
;; library named by a buffer to look up documentation.
(define import-operators '(only except prefix rename for library))
(define header-words (append '(import export open) import-operators))
(for-each
  (lambda (lib)
    (when (memq (car lib) '(chezscheme scheme rnrs))
      (hashtable-set! chez-libraries lib
        (filter-map
          (lambda (name)
            (and (not (memq name header-words)) (hashtable-contains? core-guides name)
                 (cons (symbol->string name) (core-decl name))))
          (library-exports lib)))))
  (library-list))

;; Import operators are contextual. For instance, the "prefix" in
;; (rename (shop) (prefix tag)) is a selected identifier, not an operator.
(define (header-options b form)
  (define lib (library-form b))
  (define header (imports b))
  (define exports (and lib (nth (children lib) 2)))
  (define (import-position? spec)
    (or (eq? spec form)
        (and (memq (head spec) '(prefix only except rename for))
             (import-position? (nth (children spec) 1)))))
  (cond
    [(not form) '()]
    [(eq? form lib) '(library)]
    [(eq? form exports) '(export)]
    [(memq form (children exports)) '(rename)]
    [(eq? form header) (if lib '(import) '(import library))]
    [(and (eq? (head header) 'import) (exists import-position? (cdr (children header))))
     (if (equal? (path-extension (buffer-path b)) "moi")
         '(open only except rename prefix) import-operators)]
    [else '()]))
(define (header-binding b form name)
  (define lib (library-form b))
  (core-decl
    (cond
      [(and (eq? name 'library) (not (eq? form lib))) 'import-library]
      [(and (eq? name 'rename) lib (memq form (children (nth (children lib) 2)))) 'export-rename]
      [else name])))
