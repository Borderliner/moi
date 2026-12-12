(import (chezscheme) (app model))

(assert (= 1 (update initial '(tap 100 200))))
(assert (= 2 (update 2 '(resume))))
(display "PASS counter model\n")
