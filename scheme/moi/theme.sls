(library (moi theme)
  (export theme? night day high-contrast derive color type-size font space radius motion
          contrast-ratio contrast-issues glass-opacity)
  (import (chezscheme) (prefix (moi motion) m:))

  ;; Keep the token tables private. Derivation only replaces the affected
  ;; entries, so siblings can share a theme without sharing mutable state.
  (define-record-type theme (fields groups))
  (define (lookup theme group key)
    (let* ([table (assq group (theme-groups theme))]
           [entry (and table (assq key (cdr table)))])
      (unless entry (error 'theme "unknown token" group key))
      (cadr entry)))
  (define (color theme key) (lookup theme 'color key))
  (define (type-size theme key) (lookup theme 'type key))
  (define (font theme) (lookup theme 'font 'family))
  (define (space theme key) (lookup theme 'space key))
  (define (radius theme key) (lookup theme 'radius key))
  (define (motion theme key) (lookup theme 'motion key))

  (define (rgb? v) (and (fixnum? v) (<= 0 v #xffffff)))
  (define (dimension? v) (and (real? v) (finite? (inexact v)) (>= v 0)))
  (define (font-path? v)
    (or (not v)
        (and (string? v) (> (string-length v) 0)
             (let loop ([i 0] [first? #t])
               (if (= i (string-length v)) (not first?)
                   (let ([ch (string-ref v i)])
                     (and (not (memv ch '(#\\ #\: #\nul)))
                          (not (and first? (memv ch '(#\. #\/))))
                          (loop (+ i 1) (char=? ch #\/)))))))))
  (define (valid? group key v)
    (case group
      [(color) (rgb? v)]
      [(type) (and (dimension? v) (<= 1 v 1024))]
      [(font) (font-path? v)]
      [(radius) (dimension? v)]
      [(space) (and (dimension? v) (or (not (memq key '(control field))) (>= v 44)))]
      [(motion) (or (not v) (m:curve? v))]
      [(surface) (and (dimension? v) (<= v 1))]
      [else #f]))
  (define (replace table key value)
    (cons value (remq (assq key table) table)))
  (define (override base change)
    (unless (and (list? change) (= (length change) 3))
      (error 'derive "expected (group token value)" change))
    (let* ([group (car change)] [key (cadr change)] [v (caddr change)]
           [groups (theme-groups base)])
      (lookup base group key)
      (unless (valid? group key v) (error 'derive "invalid token value" change))
      (let* ([value (if (string? v) (string->immutable-string v) v)]
             [entries (replace (cdr (assq group groups)) key (list key value))])
        (make-theme (replace groups group (cons group entries))))))
  (define (derive base . changes)
    (unless (theme? base) (error 'derive "expected a base theme" base))
    (fold-left override base changes))

  (define night
    (make-theme
      (list
        '(color (background #x111b25) (surface #x1e2e3c) (control #x253949)
                (hover #x2a4154) (pressed #x34546a) (text #xeff8f6) (muted #xc1d4df)
                (accent #x9bf1c9) (accent-hover #xb4ffdc) (accent-pressed #x71ccab)
                (on-accent #x111b25) (focus #xffbf72) (outline #x99b3c5)
                (info #x86cdf6) (danger #xff98a0))
        '(type (caption 14) (body 18) (control 17) (title 26) (display 34))
        '(font (family #f))
        '(space (indicator 5) (xs 4) (sm 8) (md 12) (lg 16) (xl 20) (control 52) (field 56) (ring 3))
        '(radius (mark 6) (control 13) (panel 20) (pill 32))
        (list 'motion (list 'quick (m:tween .14)) (list 'move (m:tween .24))
              (list 'bounce (m:spring 3.4 .52)))
        '(surface (opacity .90)))))

  (define day
    (derive night
      '(color background #xf2f7f5) '(color surface #xffffff) '(color control #xe2eeeb)
      '(color hover #xd1e7e1) '(color pressed #xc3ded6) '(color text #x102f30)
      '(color muted #x385754) '(color accent #x00634e) '(color accent-hover #x005340)
      '(color accent-pressed #x003f32) '(color on-accent #xffffff) '(color focus #x994100)
      '(color outline #x53746e) '(color info #x154e90) '(color danger #xa02641)))
  (define high-contrast
    (derive night
      '(color background #x000000) '(color surface #x101010) '(color control #x171717)
      '(color hover #x242424) '(color pressed #x333333) '(color text #xffffff)
      '(color muted #xe1e1e1) '(color accent #x87ffe3) '(color on-accent #x000000)
      '(color focus #xffff00) '(color outline #xffffff) '(space ring 4)
      '(radius control 6) '(radius panel 10) '(surface opacity 1)))

  (define (channel rgb bits) (fxand #xff (fxsrl rgb bits)))
  (define (linear c)
    (let ([s (/ c 255.0)])
      (if (<= s .04045) (/ s 12.92) (expt (/ (+ s .055) 1.055) 2.4))))
  (define (luminance rgb)
    (unless (rgb? rgb) (error 'contrast-ratio "expected a packed RGB color" rgb))
    (+ (* .2126 (linear (channel rgb 16))) (* .7152 (linear (channel rgb 8)))
       (* .0722 (linear (channel rgb 0)))))
  (define (ratio a b) (/ (+ .05 (max a b)) (+ .05 (min a b))))
  (define (contrast-ratio a b) (ratio (luminance a) (luminance b)))
  (define (contrast-issues theme)
    (define (check foreground backgrounds minimum)
      (map (lambda (bg) (list foreground bg))
           (filter (lambda (bg)
                     (< (contrast-ratio (color theme foreground) (color theme bg)) minimum))
                   backgrounds)))
    (let ([bases '(background surface control hover pressed)])
      (append (check 'text bases 4.5) (check 'muted bases 4.5)
              (check 'on-accent '(accent accent-hover accent-pressed) 4.5)
              (check 'accent '(background surface) 4.5)
              (check 'outline bases 3) (check 'focus '(background surface) 3))))

  ;; Bound the sRGB tint over every backdrop between black and white.
  ;; A foreground inside that luminance interval could disappear entirely.
  (define (glass-opacity theme accelerated? allowed?)
    (define alpha (lookup theme 'surface 'opacity))
    (define tint (color theme 'surface))
    (define (limit background round)
      (define (component bits)
        (exact (round (+ (* alpha (channel tint bits)) (* (- 1 alpha) background)))))
      (luminance (+ (* 65536 (component 16)) (* 256 (component 8)) (component 0))))
    (if (or (not accelerated?) (not allowed?) (= alpha 1)) 1
        (let ([low (limit 0 floor)] [high (limit 255 ceiling)])
          (define (legible? key)
            (let ([fg (luminance (color theme key))])
              (>= (ratio fg (min high (max low fg))) (if (eq? key 'focus) 3 4.5))))
          (if (for-all legible? '(text muted accent focus)) alpha 1)))))
