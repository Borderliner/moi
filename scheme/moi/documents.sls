(library (moi documents)
  (export open! save! folder! selection standard-directory from-path
          document? locator folder? name children read-bytes read-text
          write-bytes! write-text! retain! persisted? release!)
  (import (chezscheme))

  ;; Store locators as data. A handle never owns an open descriptor or a
  ;; permanent grant. A provider can revoke access between any two calls.
  (define-record-type (document make-document document?)
    (fields (immutable source locator) (immutable directory folder?)))
  (define maximum (* 64 1024 1024))
  (define (content? s)
    (and (> (string-length s) 10) (string=? (substring s 0 10) "content://")))
  (define (clean? s)
    (and (string? s) (positive? (string-length s)) (not (memv #\nul (string->list s)))))
  (define from-path
    (case-lambda
      [(path) (from-path path #f)]
      [(path directory?)
       (unless (and (clean? path) (or (path-absolute? path) (content? path)) (boolean? directory?))
         (error 'from-path "expected an absolute path or content URI and an optional folder flag" path))
       (make-document path directory?)]))

  ;; Selection commands run on the SDL thread. Document I/O can block on
  ;; a remote provider. Do not retain movable Scheme storage across it.
  (define invoke (foreign-procedure __collect_safe "moi_document_query" (int void* void* int) void*))
  (define put (foreign-procedure "moi_document_copy" (void* u8* size_t) void*))
  (define reply-length (foreign-procedure "moi_document_length" (void*) int))
  (define take (foreign-procedure "moi_document_take" (void* u8*) void))
  (define discard (foreign-procedure "moi_document_take" (void* void*) void))
  (define (buffer bytes proc)
    (let ([p 0] [n (bytevector-length bytes)])
      (dynamic-wind
        (lambda () (set! p (foreign-alloc (+ n 1))))
        (lambda () (put p bytes n) (foreign-set! 'unsigned-8 p n 0) (proc p))
        (lambda () (foreign-free p)))))
  (define (query op text arg)
    (buffer (string->utf8 text)
      (lambda (path)
        (let ([reply (if (bytevector? arg)
                         (buffer arg (lambda (p) (invoke op path p (bytevector-length arg))))
                         (invoke op path 0 arg))])
          (and (not (zero? reply))
               (guard (e [else (discard reply 0) (raise e)])
                 (let ([bytes (make-bytevector (reply-length reply))])
                   (take reply bytes)
                   bytes)))))))
  (define (request op text arg) (and (query op text arg) #t))
  (define (as-text bytes) (and bytes (utf8->string bytes)))

  (define (extensions values)
    (unless (and (list? values) (<= (length values) 64)
                 (for-all (lambda (s)
                   (and (clean? s) (<= (string-length s) 32)
                        (for-all (lambda (c)
                          (or (char<=? #\a c #\z) (char<=? #\A c #\Z) (char<=? #\0 c #\9)))
                          (string->list s)))) values))
      (error 'open! "expected a list of alphanumeric extensions without dots" values))
    (if (null? values) ""
        (fold-left (lambda (s x) (string-append s ";" x)) (car values) (cdr values))))
  (define open!
    (case-lambda
      [() (open! '() #f)]
      [(types) (open! types #f)]
      [(types many?)
       (unless (boolean? many?) (error 'open! "expected a multiple-selection flag"))
       (request (if many? 2 1) (extensions types) 0)]))
  (define (save! suggested)
    (unless (and (clean? suggested) (not (member suggested '("." "..")))
                 (not (exists (lambda (c) (memv c '(#\\ #\/ #\:))) (string->list suggested))))
      (error 'save! "expected a suggested file name without a path" suggested))
    (request 3 suggested 0))
  (define (folder!) (request 4 "" 0))

  ;; Native records are NUL-delimited so embedded newlines in filenames
  ;; survive. An empty directory is distinct from a cancelled dialog.
  (define (decode bytes)
    (and bytes
      (let ([s (utf8->string bytes)])
        (let loop ([start 0] [i 0] [out '()])
          (cond [(= i (string-length s)) (and (= i start) (reverse out))]
                [(char=? (string-ref s i) #\nul)
                 (and (> i (+ start 1))
                      (loop (+ i 1) (+ i 1)
                        (cons (make-document (substring s (+ start 1) i)
                                             (char=? (string-ref s start) #\D)) out)))]
                [else (loop start (+ i 1) out)])))))
  (define (selection)
    (let ([reply (query 5 "" 0)])
      (and reply
        (case (and (positive? (bytevector-length reply)) (integer->char (bytevector-u8-ref reply 0)))
          [(#\C) 'cancelled] [(#\P) 'denied]
          [(#\D #\F) (or (decode reply) 'failed)]
          [else 'failed]))))

  (define (standard-directory kind)
    (let* ([options '(home desktop documents downloads music pictures videos)]
           [index (memq kind options)])
      (unless index (error 'standard-directory "unknown standard folder" kind))
      (let ([path (as-text (query 13 "" (- (length options) (length index))))])
        (and (clean? path) (make-document path #t)))))
  (define (name doc)
    (let ([s (locator doc)])
      (if (content? s) (as-text (query 6 s 0))
          (let loop ([n (string-length s)])
            (if (and (> n 1) (memv (string-ref s (- n 1)) '(#\/ #\\)))
                (loop (- n 1))
                (let ([part (path-last (substring s 0 n))]) (if (equal? part "") s part)))))))
  (define (children doc)
    (unless (folder? doc) (error 'children "expected a folder handle"))
    (let ([s (locator doc)])
      (if (content? s) (decode (query 12 s 0))
          (guard (e [else #f])
            (map (lambda (item)
                   (let ([child (string-append s (if (memv (string-ref s (- (string-length s) 1))
                                                      '(#\/ #\\)) "" "/") item)])
                     (make-document child (file-directory? child))))
                 (directory-list s))))))
  (define read-bytes
    (case-lambda
      [(doc) (read-bytes doc (* 16 1024 1024))]
      [(doc limit)
       (unless (and (fixnum? limit) (<= 0 limit maximum))
         (error 'read-bytes "expected a byte limit up to 64 MiB" limit))
       (and (not (folder? doc)) (query 7 (locator doc) limit))]))
  (define (read-text doc) (as-text (read-bytes doc)))
  (define (write-bytes! doc bytes)
    (unless (and (bytevector? bytes) (<= (bytevector-length bytes) maximum))
      (error 'write-bytes! "expected at most 64 MiB of data"))
    (and (not (folder? doc)) (request 8 (locator doc) bytes)))
  (define (write-text! doc text) (write-bytes! doc (string->utf8 text)))
  (define (grant op doc mode)
    (let ([flags (case mode [(read) 1] [(write) 2] [(read-write) 3]
                   [else (error 'grant "expected read, write or read-write" mode)])])
      (and (content? (locator doc)) (request op (locator doc) flags))))
  (define retain!
    (case-lambda [(doc) (retain! doc 'read)] [(doc mode) (grant 9 doc mode)]))
  (define persisted?
    (case-lambda [(doc) (persisted? doc 'read)] [(doc mode) (grant 10 doc mode)]))
  (define release!
    (case-lambda [(doc) (release! doc 'read)] [(doc mode) (grant 11 doc mode)])))
