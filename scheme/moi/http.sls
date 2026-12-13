(library (moi http)
  (export request fetch response? status headers header body text)
  (import (chezscheme) (prefix (moi async) a:) (moi private network))

  (define-record-type response
    (fields (immutable status status) (immutable headers headers) (immutable body body)))
  (define (header res key)
    (let ([pair (find (lambda (e) (string-ci=? (car e) key)) (headers res))])
      (and pair (cdr pair))))
  (define (text res) (utf8->string (body res)))

  (define fetch
    (case-lambda
      [(method url) (fetch method url '())]
      [(method url fields) (fetch method url fields #f)]
      [(method url fields data) (fetch method url fields data 15)]
      [(method url fields data seconds) (fetch method url fields data seconds (* 4 1024 1024))]
      [(method url fields data seconds limit)
       (unless (member method '("GET" "HEAD" "POST" "PUT" "PATCH" "DELETE"))
         (error 'fetch "unsupported HTTP method" method))
       (when (and data (member method '("GET" "HEAD"))) (error 'fetch "unexpected request body"))
       (call-with-transport method url fields data seconds limit
         (lambda (h)
           (let ([code (execute! h)])
             (make-response code (response-headers h) (payload h)))))]))

  (define (request key method url . options)
    (let ([seconds (if (>= (length options) 3) (list-ref options 2) 15)])
      (a:perform key
        (lambda (report cancelled?) (apply fetch method url options))
        seconds))))
