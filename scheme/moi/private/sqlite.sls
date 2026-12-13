(library (moi private sqlite)
  (export open-database database? close! with-database transaction execute! query
          sql-null last-insert-id schema-version database-error? database-error-code)
  (import (chezscheme) (prefix (moi files) fs:))

  (define-record-type database (fields (mutable handle) (mutable depth)))
  (define-condition-type &database-error &error
    make-database-error database-error? (code database-error-code))
  (define sql-null 'sql-null)
  (define connect (foreign-procedure "moi_db_open" (string) void*))
  (define disconnect (foreign-procedure __collect_safe "sqlite3_close" (void*) int))
  (define message (foreign-procedure "moi_db_message" (void*) string))
  (define error-code (foreign-procedure "sqlite3_extended_errcode" (void*) int))
  (define prepare (foreign-procedure "moi_db_prepare" (void* string) void*))
  (define finalize (foreign-procedure __collect_safe "sqlite3_finalize" (void*) int))
  ;; Statement handles belong to SQLite. Allow Chez to collect on the
  ;; application thread while a worker blocks on I/O or a database lock.
  (define step (foreign-procedure __collect_safe "sqlite3_step" (void*) int))
  (define parameter-count (foreign-procedure "sqlite3_bind_parameter_count" (void*) int))
  (define bind-null (foreign-procedure "sqlite3_bind_null" (void* int) int))
  (define bind-long (foreign-procedure "sqlite3_bind_int64" (void* int integer-64) int))
  (define bind-real (foreign-procedure "sqlite3_bind_double" (void* int double) int))
  (define bind-bytes (foreign-procedure "moi_db_bind_bytes" (void* int int u8* int) int))
  (define columns (foreign-procedure "sqlite3_column_count" (void*) int))
  (define column-type (foreign-procedure "sqlite3_column_type" (void* int) int))
  (define column-long (foreign-procedure "sqlite3_column_int64" (void* int) integer-64))
  (define column-real (foreign-procedure "sqlite3_column_double" (void* int) double))
  (define column-size (foreign-procedure "sqlite3_column_bytes" (void* int) int))
  (define read-bytes (foreign-procedure "moi_db_read" (void* int int u8* int) int))
  (define changes (foreign-procedure "sqlite3_changes64" (void*) integer-64))
  (define inserted (foreign-procedure "sqlite3_last_insert_rowid" (void*) integer-64))

  (define (fail who handle)
    (let ([code (if (zero? handle) 14 (error-code handle))])
      (raise (condition (make-database-error code) (make-who-condition who)
                        (make-message-condition
                          (if (zero? code) "expected one SQL statement" (message handle)))))))
  (define (connection db)
    (or (database-handle db) (error 'database "connection is closed")))
  (define (last-insert-id db) (inserted (connection db)))
  (define (close! db)
    (when (database-handle db)
      (unless (zero? (database-depth db)) (error 'close! "transaction still active"))
      (unless (zero? (disconnect (connection db))) (fail 'close! (connection db)))
      (database-handle-set! db #f)))

  (define (bind stmt index value)
    (cond
      [(eq? value sql-null) (bind-null stmt index)]
      [(boolean? value) (bind-long stmt index (if value 1 0))]
      [(and (integer? value) (exact? value))
       (unless (<= -9223372036854775808 value 9223372036854775807)
         (error 'bind "integer outside signed 64-bit range" value))
       (bind-long stmt index value)]
      [(and (real? value) (finite? value)) (bind-real stmt index (inexact value))]
      [(or (string? value) (bytevector? value))
       (let ([bytes (if (string? value) (string->utf8 value) value)])
         (bind-bytes stmt index (if (string? value) 1 0) bytes (bytevector-length bytes)))]
      [else (error 'bind "unsupported SQL parameter" value)]))

  (define (column handle stmt i)
    (let ([type (column-type stmt i)])
      (case type
        [(1) (column-long stmt i)]
        [(2) (column-real stmt i)]
        [(3 4)
         (let* ([size (column-size stmt i)] [bytes (make-bytevector size)])
           (unless (positive? (read-bytes stmt i (if (= type 3) 1 0) bytes size))
             (fail 'column handle))
           (if (= type 3) (utf8->string bytes) bytes))]
        [else sql-null])))

  (define (perform db sql parameters rows?)
    (unless (and (string? sql) (not (memv #\nul (string->list sql))))
      (error 'database "expected SQL without NUL characters"))
    (let* ([handle (connection db)] [stmt (prepare handle sql)])
      (when (zero? stmt) (fail 'prepare handle))
      (dynamic-wind void
        (lambda ()
          (unless (= (length parameters) (parameter-count stmt))
            (error 'bind "incorrect number of parameters" (parameter-count stmt)))
          (do ([xs parameters (cdr xs)] [i 1 (+ i 1)]) ((null? xs))
            (unless (zero? (bind stmt i (car xs))) (fail 'bind handle)))
          (let ([count (columns stmt)])
            (unless (eq? rows? (positive? count))
              (error 'database (if rows? "use execute! for this statement" "use query for this statement")))
            (let loop ([results '()])
              (case (step stmt)
                [(101) (if rows? (reverse results) (changes handle))]
                [(100)
                 (let ([row (make-vector count)])
                   (do ([i 0 (+ i 1)]) ((= i count))
                     (vector-set! row i (column handle stmt i)))
                   (loop (cons row results)))]
                [else (fail 'step handle)]))))
        (lambda () (finalize stmt)))))

  (define (execute! db sql . args) (perform db sql args #f))
  (define (query db sql . args) (perform db sql args #t))
  (define (schema-version db) (vector-ref (car (query db "PRAGMA user_version")) 0))

  (define (transaction db thunk)
    (define depth (database-depth db))
    (define outer? (zero? depth))
    (define name (format "moi_~a" depth))
    (define release (string-append "RELEASE " name))
    (define entered? #f)
    (define committed? #f)
    (dynamic-wind
      (lambda ()
        (when entered? (error 'transaction "cannot resume a finished transaction"))
        (execute! db (if outer? "BEGIN IMMEDIATE" (string-append "SAVEPOINT " name)))
        (set! entered? #t)
        (database-depth-set! db (+ 1 depth)))
      (lambda ()
        (call-with-values thunk
          (lambda results
            (execute! db (if outer? "COMMIT" release))
            (set! committed? #t)
            (apply values results))))
      (lambda ()
        (database-depth-set! db depth)
        (unless committed?
          ;; Some SQL errors already roll back the transaction. Preserve
          ;; the original condition in that case.
          (guard (e [else (void)])
            (execute! db (if outer? "ROLLBACK" (string-append "ROLLBACK TO " name)))
            (unless outer? (execute! db release)))))))

  (define (open-database root file migrations)
    (unless (and (list? migrations) (for-all procedure? migrations))
      (error 'open-database "expected an ordered list of migration procedures"))
    (let* ([path (fs:resolve root file)] [handle (connect path)] [db (make-database handle 0)])
      (when (zero? handle) (fail 'open-database 0))
      (guard (e [else (close! db) (raise e)])
        (transaction db
          (lambda ()
            (let ([version (schema-version db)])
              (unless (<= 0 version (length migrations))
                (error 'open-database "unsupported schema version" version))
              (let loop ([remaining (list-tail migrations version)] [next (+ 1 version)])
                (unless (null? remaining)
                  ((car remaining) db)
                  (execute! db (format "PRAGMA user_version = ~a" next))
                  (loop (cdr remaining) (+ 1 next)))))))
        db)))
  (define (with-database root file migrations proc)
    (let ([db (open-database root file migrations)])
      (dynamic-wind void (lambda () (proc db)) (lambda () (close! db))))))
