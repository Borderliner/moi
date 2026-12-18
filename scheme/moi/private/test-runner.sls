(library (moi private test-runner)
  (export checked-test-name run-case run-file mismatch)
  (import (chezscheme))

  ;; Outside the CLI, including an ordinary Chez script, failures propagate.
  (define dispatch (make-parameter
    (lambda (name body) (body) (printf "PASS ~a\n" name))))
  (define (checked-test-name name)
    (unless (and (string? name) (positive? (string-length name)))
      (error 'test "expected a nonempty test name" name))
    name)
  (define (run-case name body)
    ((dispatch) (checked-test-name name) body))

  (define (source-line file line column)
    (guard (e [else #f])
      (call-with-input-file file
        (lambda (port)
          (let loop ([n line])
            (let ([s (get-line port)])
              (cond [(eof-object? s) #f] [(= n 1) s]
                    [else (loop (- n 1))])))))))

  (define (mismatch at expression wanted actual)
    (error 'expect
      (format "~a\n~a\nExpected ~s, received ~s"
        (if at (apply format "~a:~a:~a" at) "Expectation failed")
        (or (and at (apply source-line at)) (format "~s" expression))
        wanted actual)))

  (define (contains? text part)
    (let ([n (string-length part)] [m (string-length text)])
      (let loop ([i 0])
        (and (<= (+ i n) m)
             (or (string=? part (substring text i (+ i n))) (loop (+ i 1)))))))

  (define (run-file filter thunk)
    (define passed 0)
    (define failed 0)
    (define skipped 0)
    (define needle (string-foldcase filter))
    (define (run name body)
      (if (contains? (string-foldcase name) needle)
          (guard (e [else
                     (set! failed (+ 1 failed))
                     (fprintf (current-error-port) "FAIL ~a\n" name)
                     (if (condition? e) (display-condition e (current-error-port)) (write e (current-error-port)))
                     (newline (current-error-port))])
            (body)
            (set! passed (+ 1 passed))
            (printf "PASS ~a\n" name))
          (set! skipped (+ 1 skipped))))
    (parameterize ([dispatch run]) (thunk))
    (list passed failed skipped)))
