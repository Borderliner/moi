(library (consumer)
  (export scheme-total)
  (import (chezscheme) (prefix (shop) shop:))
  (define (scheme-total product) (shop:total product shop:current)))
