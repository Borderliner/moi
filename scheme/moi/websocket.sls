(library (moi websocket)
  (export perform call-with-websocket)
  (import (chezscheme) (prefix (moi async) a:) (moi private network))

  (define transmit (foreign-procedure __collect_safe "moi_net_send" (void* int) int))
  (define receive (foreign-procedure __collect_safe "moi_net_receive" (void*) int))
  (define (endpoint url)
    (define (starts? s)
      (and (>= (string-length url) (string-length s))
           (string=? s (substring url 0 (string-length s)))))
    (unless (or (starts? "ws://") (starts? "wss://"))
      (error 'websocket "expected a ws or wss URL"))
    (string-append "http" (substring url 2 (string-length url))))

  (define call-with-websocket
    (case-lambda
      [(url work) (call-with-websocket url work '())]
      [(url work headers) (call-with-websocket url work headers 10)]
      [(url work headers seconds) (call-with-websocket url work headers seconds (* 1024 1024))]
      [(url work headers seconds limit)
       (call-with-transport "WEBSOCKET" (endpoint url) headers #f seconds limit
         (lambda (h)
           (define owner (get-thread-id))
           (define active? #t)
           (define (operate thunk)
             (unless (and (= owner (get-thread-id)) active?)
               (error 'websocket "socket closed or used outside its worker"))
             (guard (e [else (set! active? #f) (raise e)]) (thunk)))
           (define (send! value)
             (operate
               (lambda ()
                 (let* ([text? (string? value)] [data (if text? (string->utf8 value) value)])
                   (unless (and (bytevector? data) (<= (bytevector-length data) limit))
                     (error 'websocket "invalid or oversized outgoing message"))
                   (check-result h (upload h data (bytevector-length data)))
                   (check-result h (transmit h (if text? 1 0)))
                   (void)))))
           (define (receive!)
             (operate
               (lambda ()
                 (case (check-result h (receive h))
                   [(0) (set! active? #f) (eof-object)]
                   [(1) (utf8->string (payload h))]
                   [(2) (payload h)]
                   [else (error 'websocket "invalid WebSocket message")]))))
           (unless (= 101 (execute! h)) (error 'websocket "upgrade rejected"))
           (dynamic-wind void (lambda () (work send! receive!)) (lambda () (set! active? #f)))))]))

  (define (perform key url work . options)
    (a:perform key
      (lambda (report cancelled?)
        (apply call-with-websocket url
          (lambda (send! receive!)
            (define (check!)
              (when (cancelled?) (error 'websocket "cancelled")))
            (work (lambda (v) (check!) (send! v))
                  (lambda () (check!) (receive!))
                  report cancelled?))
          options)))))
