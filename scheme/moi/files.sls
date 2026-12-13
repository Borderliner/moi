(library (moi files)
  (export open-root root? resolve exists? directory? entries create-directory!
          remove-directory! remove-file! move! read-bytes read-text write-bytes! write-text!)
  (import (chezscheme) (moi storage))

  (define-record-type root (fields path))
  (define replace-file (foreign-procedure "moi_replace_file" (string string) int))
  (define (open-root application)
    (let ([path (string-append (preferences-directory application) "data")])
      (when (file-symbolic-link? path) (error 'open-root "linked data directory" path))
      (unless (file-directory? path) (mkdir path))
      (make-root path)))

  ;; Use one set of portable relative names, including on Android. Reject
  ;; device names and alternate streams before submitting anything to the OS.
  (define (component? name)
    (let* ([n (string-length name)]
           [base (let loop ([i 0])
                   (if (or (= i n) (char=? (string-ref name i) #\.))
                       (string-upcase (substring name 0 i)) (loop (+ i 1))))])
      (and (> n 0) (not (memv (string-ref name (- n 1)) '(#\. #\space)))
           (not (member base '("CON" "PRN" "AUX" "NUL" "CONIN$" "CONOUT$")))
           (not (and (= (string-length base) 4)
                     (member (substring base 0 3) '("COM" "LPT"))
                     (char-numeric? (string-ref base 3))))
           (for-all (lambda (c)
                      (and (>= (char->integer c) 32)
                           (not (memv c '(#\\ #\: #\* #\? #\" #\< #\> #\|)))))
                    (string->list name)))))

  (define (resolve root name)
    (unless (and (root? root) (string? name))
      (error 'resolve "expected an application root and a relative file name" name))
    (let loop ([base (root-path root)] [start 0] [i 0])
      (if (or (= i (string-length name)) (char=? (string-ref name i) #\/))
          (let* ([part (substring name start i)] [next (string-append base "/" part)])
            (unless (component? part) (error 'resolve "invalid relative path" name))
            (when (file-symbolic-link? next) (error 'resolve "linked path" name))
            (if (= i (string-length name)) next (loop next (+ i 1) (+ i 1))))
          (loop base start (+ i 1)))))

  (define (exists? root name) (file-exists? (resolve root name)))
  (define (directory? root name) (file-directory? (resolve root name)))
  (define entries
    (case-lambda
      [(root) (list-sort string<? (directory-list (root-path root)))]
      [(root name) (list-sort string<? (directory-list (resolve root name)))]))
  (define (create-directory! root name) (mkdir (resolve root name)))
  (define (remove-directory! root name) (delete-directory (resolve root name) #t))
  (define (remove-file! root name)
    (let ([path (resolve root name)])
      (unless (file-regular? path) (error 'remove-file! "expected a file" name))
      (delete-file path #t)))
  (define (replace! old new)
    (unless (positive? (replace-file old new))
      (error 'move! "could not replace file" old new)))
  (define (move! root from to)
    (let ([path (resolve root from)])
      (unless (file-regular? path) (error 'move! "expected a file" from))
      (replace! path (resolve root to))))

  (define (read-bytes root name)
    (let ([p (open-file-input-port (resolve root name))])
      (dynamic-wind void
        (lambda ()
          (let ([bytes (get-bytevector-all p)])
            (if (eof-object? bytes) #vu8() bytes)))
        (lambda () (close-port p)))))
  (define (read-text root name) (utf8->string (read-bytes root name)))

  (define (write-bytes! root name bytes)
    (unless (bytevector? bytes) (error 'write-bytes! "expected a bytevector"))
    (let* ([path (resolve root name)]
           [temporary (format "~a/.moi-~x-~x.tmp" (path-parent path)
                              (get-process-id) (random 1073741824))]
           [p (open-file-output-port temporary)]
           [installed? #f])
      (dynamic-wind void
        (lambda ()
          (put-bytevector p bytes)
          (close-port p)
          (replace! temporary path)
          (set! installed? #t))
        (lambda ()
          (unless installed?
            (guard (e [else (void)]) (close-port p))
            (guard (e [else (void)]) (delete-file temporary)))))))
  (define (write-text! root name text) (write-bytes! root name (string->utf8 text))))
