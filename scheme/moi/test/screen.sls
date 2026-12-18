(library (moi test screen)
  (export mount render! mount-at render-at! node
          focused? accessible-name role send! tap!
          text advance! pixel-differences)
  (import (chezscheme) (prefix (moi view tree) u:) (prefix (moi layout) l:))
  (define (render-at! tree component bounds)
    (u:reconcile! tree component bounds)
    tree)
  (define (mount-at component bounds)
    (render-at! (u:make-tree) component bounds))
  (define (render! tree component width height)
    (render-at! tree component (l:bounds 0 0 width height)))
  (define (mount component width height)
    (render! (u:make-tree) component width height))
  (define (node tree key)
    (let ([matches (filter (lambda (item) (equal? key (u:node-key item))) (u:nodes tree))])
      (unless (= (length matches) 1) (error 'node "expected a unique node" key (length matches)))
      (car matches)))
  (define (focused? tree key) (eq? (node tree key) (u:focused tree)))
  (define (accessible-name tree key) (u:node-accessible-name (node tree key)))
  (define (role tree key) (u:node-role (node tree key)))
  (define send! u:input!)
  (define tap!
    (case-lambda
      [(tree key) (tap! tree key 0)]
      [(tree key time)
       (let* ([n (node tree key)] [area (u:node-bounds n)]
              [x (+ (l:x area) (* .5 (l:width area)))]
              [y (+ (l:y area) (* .5 (l:height area)))])
         (send! tree (list 'down x y time))
         (send! tree (list 'up x y (+ time .08))))]))
  (define (text tree key) (u:node-name (node tree key)))
  (define advance! u:advance!)
  (define (pixel-differences expected actual width height tolerance)
    (unless (and (fixnum? tolerance) (<= 0 tolerance 255)
                 (fixnum? width) (> width 0) (fixnum? height) (> height 0)
                 (= (* 4 width height) (bytevector-length expected) (bytevector-length actual)))
      (error 'pixel-differences "invalid RGBA8 dimensions or channel tolerance"))
    (let loop ([i 0] [count 0])
      (if (= i (bytevector-length actual)) count
          (let channel ([j i])
            (cond [(= j (+ i 4)) (loop j count)]
                  [(> (abs (- (bytevector-u8-ref expected j) (bytevector-u8-ref actual j))) tolerance)
                   (loop (+ i 4) (+ count 1))]
                  [else (channel (+ j 1))]))))))
