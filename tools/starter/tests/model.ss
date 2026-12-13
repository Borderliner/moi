(import (chezscheme) (app model))

(assert (= 1 (update initial '(increment))))
(assert (= 0 (update initial '(increment unexpected))))
(assert (= 2 (update 2 '(resume))))
(assert (= 0 (update 3 '(reset))))
(display "PASS counter model\n")
