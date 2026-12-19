(import (chezscheme) (only (moi test) expect) (moi private braces) (prefix (moi json) json:))
(include "tools/editor/source.ss")
(include "tools/editor/frontend.ss")
(include "tools/editor/index.ss")
(include "tools/editor/protocol.ss")
(include "tools/editor/features.ss")

(define (parse s) (read-buffer (path+ sdk-root "test.moi") s))
(define (issues s) (frontend-issues (parse s)))
(define text
  "(import)\r\n(defn  f [x]\r\n (list   \"a   b\"   '[  a  b ]  #\\; #; (def  k   3)  x)) ; trailing\r\n")
(define expected
  "(import)\r\n(defn f [x]\r\n  (list \"a   b\" '[  a  b ] #\\; #; (def  k   3)  x)) ; trailing\r\n")
(expect expected => (format-buffer (parse text)))
(expect expected => (format-buffer (parse expected)))
(define (check-format source wanted)
  (let* ([before (parse source)] [result (format-buffer before)] [after (parse result)])
    (unless (and (null? (buffer-errors before)) (null? (buffer-errors after))
                 (equal? result wanted) (equal? result (format-buffer after))
                 (equal? (map raw (buffer-forms before)) (map raw (buffer-forms after))))
      (error 'format "unexpected or unstable formatting" source result))))
(check-format
  "(import (prefix (moi) moi/) (prefix (moi container) container/)\r\n       (only (shop) price total))\r\n"
  "(import\r\n  (prefix (moi) moi/)\r\n  (prefix (moi container) container/)\r\n  (only (shop) price total))\r\n")
(check-format
  "(library (shop)\r\n  (export\r\n    a\r\n    b\r\n    c\r\n    d\r\n    e)\r\n  (import))"
  "(library (shop)\r\n  (export a b c d e)\r\n  (import))")
(check-format
  "(library (shop) (export a b c d e f g h i j k l) (import))"
  "(library (shop)\n  (export\n    a b c d e\n    f g h i j\n    k l)\n  (import))")
(check-format
  "(library (shop) (export a ; keep\n b c d e f g\n\n h i #;ignored j k) (import))"
  "(library (shop)\n  (export\n    a ; keep\n    b c d e f\n    g\n\n    h i #;ignored\n    j k)\n  (import))")
(check-format
  "(library (shop) (export item price (rename [one x] [two y])) (import (a) (rename (b) [x u] [y v])) (def item 1))"
  "(library (shop)\n  (export\n    item price\n    (rename [one x] [two y]))\n  (import\n    (a)\n    (rename (b) [x u] [y v]))\n  (def item 1))")
(check-format
  "(library (shop) (export (rename (a one) (b two) (c three) (d four) (e five) (f six))) (import))"
  "(library (shop)\n  (export\n    (rename\n      (a one) (b two) (c three) (d four) (e five)\n      (f six)))\n  (import))")
(check-format
  "(import (a) ; keep this\n       (b) #| note |# (c)\n\n  #; (ignored) (d)) (def x 1)"
  "(import\n  (a) ; keep this\n  (b) #| note |#\n  (c)\n\n  #; (ignored)\n  (d))\n(def x 1)")
(for-each (lambda (s) (check-format s s))
          '("(import)" "(import (prefix (moi container) container/))"
            "(library (x)\n  (export one)\n  (import))"
            "(import)\n(def data '((import (a) (b)) (export a b)))"
            "(import)\n(def x (list (import a b) (export x y)))"))
(for-each (lambda (s) (expect (pair? (issues s))))
  '("(import moi/container:old)" "(import (only moi/ui/tree label))"
    "(import (prefix (moi container tree) old/))" "(import (open moi-test))"))
(expect (null? (issues "(import moi/view) (def names '(moi/container moi-test))")))
(expect (pair? (issues "(import) (defn x [a)")))
(expect (pair? (issues "(import) (defsignal missing)")))
(expect (pair? (issues "(import) (defcomputed bad 1 2)")))
(expect (pair? (issues "(import) (defmemo item [[x 1] y] y)")))
(expect (null? (issues "(import) (def x 'define) (defn sum [x] (+ x 1))")))
(expect (= 10 (issue-from (car (issues "(import) (define bad 1)")))))
(expect (issue-message (car (issues "(import (prefix (moi ui) ui/)) (ui/text 3 (bad 4))"))) => "unsupported property")
(expect (pair? (issues "(import (prefix (shop) shop:))")))
(expect (application-imports "test" '(moi moi/ui moi/canvas:draw moi-forms:forms
                                               (open app/model) (only app/tools clamp))) => '((prefix (moi) moi/) (prefix (moi ui) ui/) (prefix (moi canvas) draw/)
                  (prefix (moi-forms) forms/) (app model) (only (app tools) clamp)))
(check-format "(import moi/ui moi/canvas:draw (open app/model))"
              "(import\n  moi/ui\n  moi/canvas:draw\n  (open app/model))")
(expect (pair? (issues "(import moi/ui app/ui)")))
(expect (pair? (issues "(import moi/ui:widgets) (widgets/text 3 (bad 4))")))
;; No app code is evaluated by an editor or lint pass.
(expect (null? (issues "(import) (error 'test \"must not run\")")))
(for-each
  (lambda (path)
    (let* ([b (read-buffer path (source-text path))]
           [s (format-buffer b)] [again (read-buffer path s)])
      ;; Keep the shipped examples readable while allowing applications
      ;; to choose their own aliases or use legacy Scheme import sets.
      (let ([specs (cdr (raw (imports b)))])
        (when (exists (lambda (s) (and (pair? s) (eq? (car s) 'prefix))) specs)
          (error 'examples "use short imports" path))
        (for-each
          (lambda (s)
            (when (and (eq? (car s) 'prefix) (= 2 (string-length (symbol->string (caddr s)))))
              (error 'examples "spell out the namespace" path s)))
          (application-imports path specs)))
      (unless (and (null? (diagnostics b))
                   (equal? (map raw (buffer-forms b)) (map raw (buffer-forms again)))
                   (equal? (format-buffer again) s))
        (error 'examples "invalid example or unstable formatting" path))))
  (source-files "examples" '("moi")))
(define (assert-resolved file key expected token)
  (let* ([b (get-buffer (path+ sdk-root file))] [read? (cell-read? b key)]
         [d (resolve (bindings b) (read-name key read?) read?)])
    (expect d)
    (expect (path+ sdk-root expected) => (buffer-path (decl-source d)))
    (expect token => (id (decl-token d)))))
(assert-resolved "tests/language/main.moi" "store/sample.owner.name" "tests/language/shop.moi" "name")
(assert-resolved "tests/language/main.moi" "@products/selected.owner.name" "tests/language/shop.moi" "name")
(assert-resolved "tests/language/main.moi" "twice" "tests/language/sample.sls" "twice")
(let* ([b (get-buffer (path+ sdk-root "examples/sona/sona/collection.moi"))]
       [at (lookup (bindings b) "at")])
  (expect (detail "at" at) => "(at x y width height el)")
  (expect (origin at) => (path+ sdk-root "examples/sona/sona/art.moi"))
  (expect (origin (help-origin at)) => (path+ sdk-root "scheme/moi/view/tree.sls")))
;; A fresh checkout has no downloaded packages. Exercise the same editor
;; path with an open Scheme buffer until the verified source is available.
(let* ([manifest (json:parse (source-text "examples/palette/moi.json"))]
       [pin (json:ref (json:ref manifest "dependencies") "moi-swatches")]
       [expected (string-append "build/editor-packages/" (json:ref pin "sha256") "/moi-swatches.sls")]
       [path (path+ sdk-root expected)])
  (unless (file-regular? path)
    (hashtable-set! opened path
      (read-buffer path "(library (moi-swatches) (export ramp) (import (chezscheme)) (define (ramp h) h))")))
  (assert-resolved "examples/palette/main.moi" "ramp" expected "ramp")
  (let* ([b (get-buffer (path+ sdk-root "examples/palette/main.moi"))]
         [spec (car (last-pair (children (imports b))))]
         [link (definition-at b (start (cadr (children spec))))])
    (expect (get link "uri") => (path->uri path)))
  (hashtable-delete! opened path))
(assert-resolved "examples/hello.moi" "view/canvas" "scheme/moi/view/tree.sls" "canvas")
(assert-resolved "examples/hello.moi" "view/paint" "scheme/moi/view/tree.sls" "paint")
(assert-resolved "examples/tasks/main.moi" "view/button" "scheme/moi/view/tree.sls" "button")
(assert-resolved "examples/tasks/main.moi" "ui/button" "scheme/moi/ui.sls" "button")
(assert-resolved "examples/minimal.moi" "view/run" "scheme/moi/view.sls" "run")
(assert-resolved "examples/minimal.moi" "ui/button" "scheme/moi/ui.sls" "button")
;; Resolve internal definitions at the declaration and throughout their body.
;; Collect source positions from the reader so comments and strings are skipped.
(define (identifier-offsets b name)
  (let ([positions '()])
    (walk-identifiers b
      (lambda (a stack)
        (when (equal? (id a) name) (set! positions (cons (start a) positions)))))
    (reverse positions)))
(define (hover-text b pos) (get (hover b pos) "contents" "value"))
(let* ([b (get-buffer (path+ sdk-root "examples/daybreak/day/agenda.moi"))]
       [uses (identifier-offsets b "place")]
       [decl (target b (car uses))])
  (expect (= 4 (length uses)))
  (expect (not (lookup (bindings b) "place")))
  (for-each
    (lambda (pos)
      (expect (same-decl? decl (target b pos)))
      (expect (starts? (hover-text b pos) "```scheme\n(place x width el)\n```\n\nPosition a task control")))
    uses)
  (let ([hints (get (signatures b (+ (cadr uses) 6)) "signatures")])
    (expect (get (vector-ref hints 0) "label") => "(place x width el)")))
(let* ([b (parse (string-append "(import) (defn helper [outer] outer) "
                                "(defn f case [[x] (def alias helper)\r\n"
                                "  ;;; Ignored when a docstring is present.\r\n"
                                "  (defn helper \"Local help\" [inner] inner) (alias x)] "
                                "[[x y] (helper x)])"))]
       [call (cadr (identifier-offsets b "alias"))]
       [sibling (car (last-pair (identifier-offsets b "helper")))])
  (expect (hover-text b call) => "```scheme\n(alias inner)\n```\n\nLocal help")
  (expect (starts? (hover-text b sibling) "```scheme\n(helper outer)")))
(let* ([b (repair (parse "(import) (let ()\r\n  ;; Private note\r\n  ;;; First\r\n  ;;; Second\r\n  (defview local [x] x) (local "))]
       [pos (cadr (identifier-offsets b "local"))])
  (expect (hover-text b pos) => "```scheme\n(local x)\n```\n\nFirst\nSecond"))
(let* ([b (parse "(import) (fn [] (def a b) (def b a) (a))")]
       [pos (car (last-pair (identifier-offsets b "a")))])
  (expect (hover-text b pos) => "```scheme\na\n```\n\n"))
;; Check the actual painter calls, including the opening delimiter and the
;; namespace separator. Editors should receive one range for the whole name.
(let* ([b (get-buffer (path+ sdk-root "examples/daybreak/day/agenda.moi"))]
       [uses (identifier-offsets b "canvas/region")])
  (expect (= 2 (length uses)))
  (for-each
    (lambda (pos)
      (let* ([on-slash (hover b (+ pos 6))] [info (get on-slash "contents" "value")])
        (expect (starts? info "```scheme\n(canvas/region key bounds body ...)"))
        (expect info => (hover-text b (- pos 1)))
        (expect info => (hover-text b (+ pos 11)))
        (expect (= pos (offset-of (buffer-text b) (get on-slash "range" "start"))))
        (expect (= (+ pos 13) (offset-of (buffer-text b) (get on-slash "range" "end"))))))
    uses))
(for-each
  (lambda (suffix)
    (let* ([b (repair (parse (string-append
                "(library (test) (export) (import moi/canvas:draw) (draw/region 'badge box " suffix)))]
           [pos (car (identifier-offsets b "draw/region"))])
      (expect (pair? (buffer-errors b)))
      (expect (starts? (hover-text b pos) "```scheme\n(draw/region key bounds body ...)"))))
  '("" "\"typing" "\"typing\\"))
(let* ([s "(import moi/canvas) '(canvas/region"]
       [b (repair (parse s))])
  (expect (eq? 'null (hover b (- (string-length s) 14)))))
(define (check s) (diagnostics (parse s)))
(check-format "(defn f [{Task   id [owner as {User  name}]}] name)"
              "(defn f [{Task id [owner as {User name}]}] name)")
(expect (null? (check "(import) (defstruct T id [live? #f]) (T-new [id 1])")))
(expect (map issue-message (check "(import) (defstruct T id) (T-new [bad 1])")) => '("unknown record field"))
(expect (map issue-message (check "(import) (defstruct T id) (T-new)")) => '("missing required field id"))
(expect (map issue-message (check "(import) (defstruct T id) (T-update x [id 1] [id 2])")) => '("duplicate record field"))
(expect (null? (check "(import) (defstruct Task id) (defn view [task] task.unknown)")))
(expect (issue-message (car (check "(import) (defstruct Task [id 1]) (def t (Task-new)) t.missing"))) => "Task has no field missing")
(let* ([path (path+ sdk-root "examples/tasks/probe.moi")]
       [probe (lambda (field)
                (diagnostics
                  (read-buffer path
                    (format "(import tasks/card) (defn view [{card/Task ~a}] #t)" field))))])
  (expect (null? (probe "title")))
  (expect (issue-message (car (probe "titl"))) => "unknown field"))
;; Validate every exported name through the same re-export and lookup path
;; as a client. Examples may refer to a model in scope, so read them without
;; running application code. Check procedure call arity against the index.
(define (check-library-help lib entries)
  (define (source-arity p)
    (let ([rest (memq '& p)])
      (if rest (list (- (length p) (length rest)) 'rest) (length p))))
  (define (shown-arity p)
    (if (variadic? p) (list (sub1 (length p)) 'rest) (length p)))
  (expect (pair? entries))
  (for-each
    (lambda (entry)
      (let* ([name (string-append "sample/" (car entry))]
             [d (cdr entry)] [g (guide-for d)])
        (unless g (error 'help "missing public reference" lib name))
        (let* ([example (example-text name (guide-example g))]
               [b (parse example)] [args (parameters d)])
          (unless (and (positive? (string-length (guide-summary g)))
                       (positive? (string-length (guide-result g)))
                       (pair? (buffer-forms b)) (null? (buffer-errors b)))
            (error 'help "invalid documentation or example" lib name example))
          (unless (or (pair? args)
                      (memq (decl-original d) '(day night high-contrast sql-null null-value release-info names)))
            (error 'help "missing signature" lib name))
          ;; Readable parameter labels must still match every source arity.
          (when (and (guide-shapes g) (pair? (arglists d)) (not (type? d)))
            (unless (equal? (map source-arity (arglists d)) (map shown-arity args))
              (error 'help "signature arity mismatch" lib name (arglists d) args)))
          ;; Sibling calls in an example must exist through this re-export.
          (for-each
            (lambda (a)
              (let visit ([a a])
                (when (and (id a) (starts? (id a) "sample/")
                           (not (lookup entries (substring (id a) 7 (string-length (id a))))))
                  (error 'help "missing sibling in example" lib name (id a)))
                (for-each visit (children a))))
            (buffer-forms b))
          (when (and (pair? args) (not (eq? (head (decl-form d)) 'define-syntax)))
            (let ([found? #f])
              (define (visit a)
                (when (equal? (id (nth (children a) 0)) name)
                  (set! found? #t)
                  (let ([arity (length (cdr (children a)))])
                    (unless (exists (lambda (p)
                                      (if (variadic? p) (>= arity (- (length p) 1))
                                          (= arity (length p)))) args)
                      (error 'help "wrong example arity" name example args))))
                (for-each visit (children a)))
              (for-each visit (buffer-forms b))
              (unless found? (error 'help "missing call in example" name example)))))))
    entries))
;; Derive the inventory from the library headers, independently of the index.
;; Otherwise silently dropping an export from the index also drops its test.
(define (declared-exports lib)
  (apply append
    (map (lambda (item)
           (cond [(symbol? item) (list (symbol->string item))]
                 [(eq? (car item) 'rename) (map (lambda (p) (symbol->string (cadr p))) (cdr item))]
                 [else (error 'help "unexpected export" item)]))
         (cdr (caddr lib)))))
(define (contains-text? s part)
  (let ([limit (- (string-length s) (string-length part))])
    (let loop ([i 0])
      (and (<= i limit)
           (or (string=? part (substring s i (+ i (string-length part)))) (loop (+ i 1)))))))
;; Both clients use the same hover response for runtime behavior.
(let ([b (parse "(import moi/async moi/view moi/layout moi/reactive)
                 (async/flush) (async/watch) (view/field)
                 (layout/grid) (reactive/dependencies)")])
  (for-each
    (lambda (item)
      (let* ([pos (car (identifier-offsets b (car item)))]
             [info (hover-text b pos)])
        (expect (and info (contains-text? info (cadr item))))))
    '(("async/flush" "lane predecessors") ("async/watch" "take turns")
      ("view/field" "reject the edit") ("layout/grid" "zero size")
      ("reactive/dependencies" "first-read order"))))
;; Record helpers have distinct signatures even when they point to the
;; same declaration. Defaults are never run to get a hover example.
(let ([b (parse (string-append "(import) (defstruct Counter [count (error 'test)]) "
                   "(defstruct Task id title) (def task (Task 1 \"Test\")) "
                   "(Counter-new) (Counter-update state [count 2]) (Counter? state) "
                   "(Task? task) (Task-title task) task.title"))])
  (for-each
    (lambda (item)
      (let* ([pos (car (last-pair (identifier-offsets b (car item))))]
             [info (hover-text b (+ pos (sub1 (string-length (car item)))))])
        (expect (starts? info (string-append "```scheme\n" (cadr item) "\n")))
        (expect (contains-text? info "**Returns**"))
        (expect (contains-text? info "**Example**"))))
    '(("Task" "(Task id title)") ("Task?" "(Task? value)")
      ("Counter-new" "(Counter-new)") ("Counter?" "(Counter? value)")
      ("Counter-update" "(Counter-update record [field value] ...)")
      ("Task-title" "(Task-title record)") ("task.title" "task.title"))))
(let* ([b (read-buffer (path+ sdk-root "examples/sona/help.moi")
            "(import (rename (only sona/model deck-update) [deck-update change])) (change d [day #t])")]
       [info (hover-text b (car (identifier-offsets b "change")))])
  (expect (contains-text? info "(change record [field value] ...)"))
  (expect (contains-text? info "(change record [catalog new-value])")))
(define (check-hover-import root lib entries scheme?)
  (define syntax? (equal? lib '(moi syntax)))
  (define prefix (cond [scheme? "sample:"] [syntax? ""] [else "sample/"]))
  (define header
    (cond [scheme? (format "(import (prefix ~s sample:))" lib)]
          [syntax? "(import)"]
          [else (format "(import ~a:sample)" (join (map symbol->string lib) "/"))]))
  (define b
    (read-buffer (path+ root (if scheme? "probe.sls" "probe.moi"))
      (string-append header "\n"
        (join (map (lambda (entry) (format "(~a~a)" prefix (car entry))) entries) "\n"))))
  (for-each
    (lambda (entry call)
      (let* ([name (string-append prefix (car entry))] [d (cdr entry)] [g (guide-for d)]
             [info (hover-text b (start (car (children call))))])
        (unless (and info (starts? info (string-append "```scheme\n" (detail name d) "\n```"))
                     (contains-text? info (guide-summary g))
                     (contains-text? info (guide-result g))
                     (contains-text? info (example-text name (guide-example g))))
          (error 'help "incomplete hover at call site" lib name info))))
    entries (body b)))
(define (check-help root path)
  (let* ([form (raw (library-form (get-buffer path)))] [lib (cadr form)]
         [entries (exports-for root path)])
    (unless (equal? (declared-exports form) (map car entries))
      (error 'help "incomplete index" lib))
    (check-library-help lib entries)
    (check-hover-import root lib entries #f)
    (check-hover-import root lib entries #t)))
(for-each
  (lambda (file)
    (unless (starts? file (path+ scheme-root "moi/private/"))
      (check-help sdk-root file)))
  (source-files scheme-root '("sls")))
(define missing-hover '())
;; Example and starter libraries are opened directly by the editor. Check
;; their export tokens too, including aliases and generated accessors.
(for-each
  (lambda (path)
    (let* ([b (get-buffer path)] [lib (library-form b)])
      (when lib
        (for-each
          (lambda (token)
            (let ([info (hover-text b (start token))])
              (unless (and info (contains-text? info "**Example**"))
                (set! missing-hover (cons (list path (id token)) missing-hover)))))
          (cdr (children (nth (children lib) 2)))))))
  (append (source-files (path+ sdk-root "examples") '("moi"))
          (source-files (path+ sdk-root "tools/starter") '("moi"))))
(unless (null? missing-hover)
  (error 'help "missing example library hover" (reverse missing-hover)))
;; Exercise the real Sona pin even on a checkout without downloaded packages.
(let* ([root (path+ sdk-root "examples/sona")]
       [path (path+ (package-root root "moi-mpv") "moi-mpv.sls")]
       [source "(library (moi-mpv) (export audio-tracks) (import (chezscheme)) (define (audio-tracks) '()))"]
       [local (read-buffer (path+ root "moi-mpv.sls") source)])
  (expect (not (guide-for (lookup (own-bindings local) "audio-tracks"))))
  (unless (file-regular? path) (hashtable-set! opened path (read-buffer path source)))
  (reset-index!)
  (let* ([b (get-buffer (path+ root "sona/app.moi"))]
         [token (find (lambda (item) (eq? (raw item) 'moi-mpv:mpv)) (children (imports b)))]
         [d (lookup (bindings b) "mpv/audio-tracks")])
    (expect (get (definition-at b (start token)) "uri") => (path->uri path))
    (expect (detail "mpv/audio-tracks" d) => "(mpv/audio-tracks)")
    (when (file-regular? path) (expect (guide-for d))))
  (hashtable-delete! opened path)
  (reset-index!))
;; Check every cached package, including sublibraries, offline. Older
;; immutable archives use the frozen catalog until their pins change.
(define package-catalog
  (vector->list (json:ref (json:parse (source-text "registry/registry-v1.json")) "packages")))
(for-each
  (lambda (entry)
    (let* ([key (json:ref entry "name")] [version (json:ref entry "version")]
           [root (join (list sdk-root "build/editor-packages" (json:ref entry "sha256")) "/")]
           [path (path+ root (string-append key ".sls"))])
      (when (file-regular? path)
        (unless (archive-metadata (json:ref entry "sha256")) (error 'help "undocumented pin" key version))
        (for-each (lambda (file) (check-help root file)) (source-files root '("sls"))))))
  package-catalog)
(expect (json:ref (legacy-metadata "c905a772cd1b08792db33aa37b73962d1d75980a392c3f5c5186b2f65233e36a") "moi-mpv"))
(expect (not (legacy-metadata (make-string 64 #\0))))
(let* ([view (exports-for sdk-root (module-path sdk-root '(moi view)))]
       [tree (lookup view "make-tree")] [direction (lookup view "node-direction")])
  (expect (detail "make-tree" tree) => "(make-tree)")
  (expect (detail "node-direction" direction) => "(node-direction node)")
  (expect (not (eq? (guide-for direction) (guide-for (lookup view "direction"))))))
;; Chez exposes a bit per accepted argument count. Check our public call
;; shapes against the runtime without invoking any of the procedures.
(define (signature-mask args)
  (if (exists (lambda (s) (variadic? (list s))) args)
      (ash -1 (sub1 (length args))) (ash 1 (length args))))
(let ([exports (library-exports '(chezscheme))])
  (for-each
    (lambda (name)
      (let* ([guide (hashtable-ref core-guides name #f)]
             [example (parse (example-text (symbol->string name) (guide-example guide)))])
        (unless (and (pair? (guide-shapes guide)) (positive? (string-length (guide-summary guide)))
                     (positive? (string-length (guide-result guide)))
                     (null? (buffer-errors example)) (pair? (buffer-forms example)))
          (error 'help "invalid Chez reference" name))
        (unless (or (memq name exports) (memq name '(import-library export-rename for open)))
          (error 'help "unknown Chez binding" name))
        (when (and (memq name exports) (top-level-bound? name) (procedure? (top-level-value name)))
          (unless (= (procedure-arity-mask (top-level-value name))
                     (apply bitwise-ior (map signature-mask (guide-shapes guide))))
            (error 'help "Chez signature mismatch" name)))))
    (vector->list (hashtable-keys core-guides))))
(let* ([app (bindings (read-buffer (path+ sdk-root "test.moi") "(import)"))]
       [lib (read-buffer (path+ sdk-root "test.sls")
              "(library (test) (export) (import (prefix (rename (only (rnrs base (6)) list) (list items)) s:) (except (chezscheme) list)))")]
       [names (bindings lib)])
  (expect (lookup app "list"))
  (for-each (lambda (s) (expect (not (lookup app s))))
            '("define" "lambda" "define-syntax" "define-record-type" "prefix"))
  (expect (not (lookup names "list")))
  (expect (lookup names "lambda"))
  (expect (not (lookup names "s:map")))
  (expect (eq? (guide-for (lookup names "s:items")) (guide-for (lookup app "list"))))
  (expect (detail "s:items" (lookup names "s:items")) => "(s:items value ...)"))
(for-each
  (lambda (text)
    (let* ([b (read-buffer (path+ sdk-root "scope.moi") text)]
           [token (car (last-pair (children (cadr (buffer-forms b)))))]
           [d (target b (start token))])
      (expect (and d (eq? (decl-source d) b) (not (guide-for d))))))
  '("(import) (let list ([x 0]) list)"
    "(import) (let-values ([(list) (values 1)]) list)"
    "(import) (fn [list] list)"))
(display "PASS public SDK and Chez editor help, diagnostics and idempotent, datum-preserving formatting\n")
