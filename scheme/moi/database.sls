(library (moi database)
  (export open-database database? close! with-database perform transaction execute! query
          sql-null last-insert-id schema-version database-error? database-error-code
          define-entity create-table! save! find-by-id all delete-by-id! query-entities)
  (import (chezscheme) (moi private sqlite) (prefix (moi async) a:))

  ;; Open and close on the worker. A lane prevents a subsequent write
  ;; overtaking earlier work submitted for the same root and filename.
  (define perform
    (case-lambda
      [(key root file migrations work) (perform key root file migrations work #f)]
      [(key root file migrations work timeout)
       (unless (procedure? work) (error 'perform "expected a database worker"))
       (a:perform key
         (lambda (report cancelled?)
           (with-database root file migrations
             (lambda (db)
               (and (not (cancelled?)) (work db report cancelled?)))))
         timeout (list 'sqlite root file))]))

  (define-record-type entity (fields table columns types construct extract))
  (define (identifier name)
    (unless (and (string? name) (positive? (string-length name))
                 (for-all (lambda (c) (or (char-alphabetic? c) (char-numeric? c)
                                          (memv c '(#\- #\_))))
                          (string->list name)))
      (error 'define-entity "invalid SQL identifier" name))
    (string-append "\"" name "\""))

  (define (checked type value)
    (unless (case type
              [(integer) (and (integer? value) (exact? value)
                              (<= -9223372036854775808 value 9223372036854775807))]
              [(real) (and (flonum? value) (finite? value))]
              [(text) (string? value)]
              [(boolean) (boolean? value)]
              [(blob) (bytevector? value)])
      (error 'entity "invalid field type" type value))
    value)

  ;; Generate the public constructor, field accessors and a table descriptor
  ;; in the caller's scope. SQL values always travel as bound parameters.
  (define-syntax define-entity
    (lambda (form)
      (syntax-case form ()
        [(_ name table [key kt primary] [field type] ...)
         (and (identifier? #'name)
              (eq? (syntax->datum #'primary) 'primary-key)
              (memq (syntax->datum #'kt) '(integer text))
              (for-all identifier? (syntax->list #'(key field ...)))
              (for-all (lambda (t) (memq t '(integer text real blob boolean)))
                       (syntax->datum #'(type ...))))
         (let* ([base (symbol->string (syntax->datum #'name))]
                [slots (syntax->list #'(key field ...))]
                [names (map (lambda (x) (symbol->string (syntax->datum x))) slots)])
           (define (id . parts)
             (datum->syntax #'name (string->symbol (apply string-append parts))))
           (let loop ([xs names] [used '("entity")])
             (unless (null? xs)
               (when (member (string-downcase (car xs)) used)
                 (syntax-violation 'define-entity "duplicate or reserved field" form))
               (loop (cdr xs) (cons (string-downcase (car xs)) used))))
           (with-syntax ([ctor (id "make-" base)] [pred (id base "?")] [descriptor (id base "-entity")]
                         [(getter ...) (map (lambda (f) (id base "-" f)) names)]
                         [(slot ...) slots]
                         [(kind ...) #'(kt type ...)])
             #'(begin
                 (define-record-type (name raw pred)
                   (fields (immutable slot getter) ...))
                 (define (ctor slot ...)
                   (raw (checked 'kind slot) ...))
                 (define descriptor
                   (make-entity (identifier table)
                     (map (lambda (s) (identifier (symbol->string s))) '(slot ...))
                     '(kind ...) ctor
                     (lambda (item)
                       (unless (pred item) (error 'save! "wrong entity record" item))
                       (list (getter item) ...)))))))]
        [_ (syntax-violation 'define-entity
             "expected name, table, [id integer/text primary-key] and [field type] pairs" form)])))

  (define (join xs)
    (if (null? xs) ""
        (apply string-append (car xs) (map (lambda (x) (string-append ", " x)) (cdr xs)))))
  (define (create-table! db spec)
    (let ([fields (map (lambda (name type)
                         (string-append name
                           (case type
                             [(integer boolean) " INTEGER"]
                             [(real) " REAL"] [(blob) " BLOB"] [else " TEXT"])
                           " NOT NULL"
                           (if (eq? type 'boolean) (format " CHECK (~a IN (0,1))" name) "")))
                       (entity-columns spec) (entity-types spec))])
      (execute! db (format "CREATE TABLE ~a (~a, PRIMARY KEY (~a)) STRICT"
                     (entity-table spec) (join fields) (car (entity-columns spec))))))
  (define (save! db spec item)
    (define names (entity-columns spec))
    (define (assign name) (format "~a=excluded.~a" name name))
    (apply execute! db
      (format "INSERT INTO ~a (~a) VALUES (~a) ON CONFLICT (~a) DO ~a"
        (entity-table spec) (join names) (join (map (lambda (_) "?") names)) (car names)
        (if (null? (cdr names)) "NOTHING"
            (string-append "UPDATE SET " (join (map assign (cdr names))))))
      ((entity-extract spec) item)))
  (define (query-entities db spec sql . args)
    (define (decode type value)
      (if (eq? type 'boolean)
          (case value [(0) #f] [(1) #t] [else (error 'query-entities "invalid boolean" value)])
          value))
    (map (lambda (row)
           (apply (entity-construct spec)
             (map decode (entity-types spec) (vector->list row))))
         (apply query db sql args)))
  (define (select spec)
    (format "SELECT ~a FROM ~a" (join (entity-columns spec)) (entity-table spec)))
  (define (all db spec)
    (query-entities db spec (format "~a ORDER BY ~a" (select spec) (car (entity-columns spec)))))
  (define (find-by-id db spec id)
    (let ([results (query-entities db spec
                     (format "~a WHERE ~a=?" (select spec) (car (entity-columns spec)))
                     (checked (car (entity-types spec)) id))])
      (and (pair? results) (car results))))
  (define (delete-by-id! db spec id)
    (execute! db (format "DELETE FROM ~a WHERE ~a=?" (entity-table spec) (car (entity-columns spec)))
      (checked (car (entity-types spec)) id))))
