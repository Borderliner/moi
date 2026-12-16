(library (test-plugin)
  (export answer)
  (import (chezscheme))
  (define answer (foreign-procedure "test_plugin_answer" (int) int)))
