(import (chezscheme) (probe) (test-plugin))
(run-probe (lambda () (assert (= 42 (answer 40)))))
