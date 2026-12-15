(library (test-provider)
  (export check)
  (import (chezscheme) (prefix (moi playback) playback/))
  (define check (foreign-procedure "test_provider_check" () int)))
