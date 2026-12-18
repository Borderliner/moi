(import (chezscheme) (only (moi test) expect) (probe) (test-plugin))
(run-probe (lambda () (expect (= 42 (answer 40)))))
