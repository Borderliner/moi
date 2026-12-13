(library (folio model)
  (export initial loaded change committed fail busy pending finish-load current draft visible notes navigation layer notice
          folders can-save? note-id folder title body)
  (import (chezscheme) (only (moi model) define-model) (prefix (moi navigation) n:))

  (define folders '("Studio" "Travel" "Home"))
  (define (note-id item) (vector-ref item 0))
  (define (folder item) (vector-ref item 1))
  (define (title item) (vector-ref item 2))
  (define (body item) (vector-ref item 3))
  (define (home) (n:start (n:screen 'library #f "All") (n:screen 'search #f "")))
  (define-model book [path (home)] [items '()] [overlay #f] [warning #f]
                     [pending #f] [link #f])
  (define initial (make-book))
  (define navigation book-path)
  (define notes book-items)
  (define layer book-overlay)
  (define notice book-warning)
  (define (current m) (n:current (navigation m)))
  (define (draft m) (n:state (current m)))
  (define (lookup rows key) (find (lambda (item) (equal? (note-id item) key)) rows))
  (define (valid? rows page)
    (let ([v (n:state page)])
      (case (n:name page)
        [(library) (member v (cons "All" folders))]
        [(search) (string? v)]
        [(note) (and (vector? v) (= 4 (vector-length v))
                     (eqv? (note-id v) (n:argument page))
                     (or (not (note-id v)) (lookup rows (note-id v)))
                     (member (folder v) folders) (string? (title v)) (string? (body v)))]
        [else #f])))
  (define (loaded rows snapshot)
    (book-update initial [items rows]
      [path (n:restore (home) snapshot (lambda (page) (valid? rows page)))]))
  (define pending book-pending)
  (define (busy m status) (book-update m [pending status]))
  (define (finish-load m result)
    (if (book-link m) (change result (book-link m)) result))
  (define (fail m text) (book-update m [warning text] [pending #f]))
  (define (committed m rows)
    (book-update m [items rows] [path (n:back (navigation m))] [overlay #f] [warning #f]))
  (define (can-save? m)
    (and (eq? (n:name (current m)) 'note)
         (exists (lambda (c) (not (char-whitespace? c))) (string->list (title (draft m))))))
  (define (contains? text needle)
    (let ([s (string-foldcase text)] [n (string-length needle)])
      (let loop ([i 0])
        (and (<= (+ i n) (string-length s))
             (or (string=? (substring s i (+ i n)) needle) (loop (+ i 1)))))))
  (define (visible m page)
    (let* ([value (n:state page)] [search? (eq? 'search (n:name page))]
           [query (and search? (string-foldcase value))])
      (filter (lambda (note)
                (if search?
                    (or (contains? (title note) query) (contains? (body note) query))
                    (or (string=? value "All") (string=? (folder note) value))))
              (notes m))))
  (define (dirty? m)
    (let ([s (draft m)])
      (and (eq? (n:name (current m)) 'note)
           (if (note-id s) (not (equal? s (lookup (notes m) (note-id s))))
               (or (not (string=? "" (title s))) (not (string=? "" (body s))))))))
  (define (change m event)
    (define path (navigation m))
    (define v (draft m))
    (define (route next) (if (eq? next path) m (book-update m [path next] [overlay #f])))
    (define (modal x) (book-update m [overlay x]))
    (define (edit next) (route (n:set-state path next)))
    (define (open item)
      (if item (route (n:push path (n:screen 'note (note-id item) item))) m))
    (cond
      [(pending m)
       (if (and (eq? (pending m) 'loading) (eq? (car event) 'open-url))
           (book-update m [link event]) m)]
      [else
       (case (car event)
         [(navigation)
          (let ([next (n:handle path event)])
            (if (and (not (eq? (current m) (n:current next))) (dirty? m))
                (book-update m [overlay 'discard]
                  [path (n:gesture path (list 'navigation (n:id (current m)) 'cancel 0))])
                (route next)))]
         [(back) (if (dirty? m) (modal 'discard) (route (n:back path)))]
         [(discard) (route (n:back path))]
         [(new) (open (vector #f (if (member v folders) v (car folders)) "" ""))]
         [(open) (open (lookup (notes m) (cadr event)))]
         [(open-url)
          (let ([parts (n:link-parts "moi-folio" (cadr event))])
            (if (and parts (= 2 (length parts)) (equal? (car parts) "note")
                     (not (eq? (n:name (current m)) 'note))
                     (for-all char-numeric? (string->list (cadr parts))))
                (open (lookup (notes m) (string->number (cadr parts)))) m))]
         [(pick) (modal 'folders)]
         [(close) (modal #f)]
         [(acknowledge) (book-update m [warning #f])]
         [(filter search) (edit (cadr event))]
         [(field)
          (let ([copy (vector-copy v)])
            (vector-set! copy (cadr event) (caddr event))
            (edit copy))]
         [else m])])))
