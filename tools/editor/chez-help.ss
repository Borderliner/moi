;; Public Scheme syntax and procedures. Each entry supplies the call
;; shapes, a short description, the result or effect, and a source example.
;; Header operators are resolved from the surrounding import or export.
(document-core!
 '((import (("import-set ..."))
    "Choose the libraries available to this file. A .moi file already has the application prelude. Use `(import)` when no extra libraries are needed."
    "In .moi, a path uses its last segment as the namespace. Use `path:alias` to choose another name, `open` for direct access or `only` to select names."
    "(@ moi/ui)\n(ui/text \"Today\")")
   (open (("library/path"))
    "Import all public names directly in a .moi file. With a plain path you would call `ui/text` instead."
    "Makes names such as `text` available without a namespace. Use a qualified import if names collide."
    "(import (@ moi/ui))\n(text \"Today\")")
   (prefix (("import-set" "prefix"))
    "Qualify every name in an import set. In .moi use a namespace ending in `/`, such as `ui/`. Nest `only` inside `prefix` to select names first."
    "Imports `text` as `ui/text` in this example. The original name stays unbound by this import."
    "(import (@ (moi ui) ui/))\n(ui/text \"Hello\")")
   (only (("import-set" "name ..."))
    "Keep just the listed names from a library or another import set."
    "Imports those names with their current spelling." "(import (@ (moi ui) text button))\n(text \"Ready\")")
   (except (("import-set" "name ..."))
    "Leave out the listed names, for example to avoid conflicts with another library."
    "Imports all remaining bindings." "(import (@ (moi ui) button))")
   (rename (("import-set" "(original local) ..."))
    "Give selected imports new names. Use `only` first if the other exports should stay out of scope."
    "Replaces each original spelling with the local spelling and keeps the remaining imports."
    "(import (@ (only (moi ui) text) (text title)))\n(title \"Today\")")
   (library (("(name ...)" "(export ...)" "(import ...)" "body ..."))
    "Define a reusable library. Put the public names in `export` and dependencies in `import`. Match the library name to its path."
    "Makes the exported bindings available to other files." "(@ (shop prices)\n  (export total)\n  (import)\n  (defn total [items] (apply + items)))")
   (export (("name-or-rename ..."))
    "List the local or imported names that other files may use. Place this clause before `import` in a library."
    "Publishes the listed bindings and keeps unlisted definitions private."
    "(library (shop prices)\n  (@ total)\n  (import)\n  (defn total [items] (apply + items)))")
   (export-rename (("(local public) ..."))
    "Expose a binding under another name in a library's export clause."
    "Importers see the public name. The local name stays unchanged." "(export (@ (total sum)))")
   (for (("import-set" "level ..."))
    "In Scheme libraries, select the phases where an import is needed, such as `run` and `expand`."
    "Makes bindings available at the specified phases." "(import (@ (rnrs base) run expand))")
   (import-library (("(library-name ...)"))
    "In Scheme, explicitly identify a library reference inside an import set."
    "Selects the exports of that library." "(import (@ (rnrs base)))")))

(document-core!
 '((list (("value ..."))
    "Collect zero or more values in order. Each argument becomes one element, even if it is itself a list."
    "A proper list. With no arguments the result is the empty list."
    "(@ 'add 42)  ; (add 42)")
   (cons (("first" "rest"))
    "Make a pair. When `rest` is a list, this adds one element at the front and shares the existing tail."
    "A new pair." "(@ 1 '(2 3))  ; (1 2 3)")
   (cons* (("value" "more ..."))
    "Build a chain of pairs using the last argument as the tail."
    "The resulting chain, or the sole argument when given one value." "(@ 1 2 '(3 4))  ; (1 2 3 4)")
   (car (("pair")) "Read the first part of a pair. A list must be nonempty." "The first element." "(@ '(a b c))  ; a")
   (cdr (("pair")) "Read the second part of a pair. For a nonempty list this skips its first item."
    "The tail, which can be empty." "(@ '(a b c))  ; (b c)")
   (cadr (("pair")) "Take the car of the cdr." "The second element of a list." "(@ '(a b c))  ; b")
   (caddr (("pair")) "Skip two pairs and read the next item." "The third element of a list." "(@ '(a b c))  ; c")
   (cadddr (("pair")) "Skip three pairs and read the next item." "The fourth element of a list." "(@ '(a b c d))  ; d")
   (caar (("pair")) "Read the car of the first pair." "The first element of the first pair." "(@ '((x 1) (y 2)))  ; x")
   (cdar (("pair")) "Read the cdr of the first pair." "The tail of the first pair." "(@ '((x . 1) (y . 2)))  ; 1")
   (cddr (("pair")) "Take the cdr twice." "The tail after the first two elements." "(@ '(a b c))  ; (c)")
   (length (("list")) "Count the elements of a proper list." "A nonnegative integer." "(@ '(red green blue))  ; 3")
   (make-list (("count") ("count" "fill")) "Allocate a list of the requested length. Supply a fill value to initialize each element."
    "A list of `count` elements." "(@ 3 0)  ; (0 0 0)")
   (list-ref (("list" "index")) "Select an element by zero-based index. The index must be in range."
    "The element at the given index." "(@ '(a b c) 1)  ; b")
   (list-head (("list" "count")) "Copy the first `count` elements of the list." "A list containing the prefix." "(@ '(a b c) 2)  ; (a b)")
   (list-tail (("list" "count")) "Skip `count` links without copying the remainder." "The remaining tail." "(@ '(a b c) 2)  ; (c)")
   (last-pair (("pair")) "Follow the chain of pairs to the last one. The input must be nonempty and finite."
    "The last pair, including its tail." "(@ '(a b c))  ; (c)")
   (append (("list ...")) "Join lists in order. All arguments except the last must be proper lists. The final tail is shared."
    "The concatenated list, or the empty list with no arguments." "(@ '(a b) '(c d))  ; (a b c d)")
   (reverse (("list")) "Copy a proper list in reverse order." "A new list." "(@ '(1 2 3))  ; (3 2 1)")
   (iota (("count")) "Count from zero up to but excluding a nonnegative integer." "A list of integers." "(@ 4)  ; (0 1 2 3)")
   (map (("procedure" "list" "more-lists ..."))
    "Call the procedure once per position. With multiple lists, all lengths must match and the procedure receives one item from each list."
    "A list of results in input order." "(@ + '(1 2 3) '(10 20 30))  ; (11 22 33)")
   (for-each (("procedure" "list" "more-lists ..."))
    "Call a procedure for each position from left to right. Supply equal-length lists for multiple inputs."
    "An unspecified value. Use for side effects." "(@ display '(1 2 3))")
   (filter (("predicate" "list")) "Keep items for which the single-argument predicate returns a true value."
    "The matching elements in their original order." "(@ even? '(1 2 3 4))  ; (2 4)")
   (remp (("predicate" "list")) "Remove items for which the predicate returns a true value."
    "The remaining elements in order." "(@ even? '(1 2 3 4))  ; (1 3)")
   (partition (("predicate" "list")) "Split a list by a predicate, preserving the order in each group."
    "Two lists as separate values, matches first." "(let-values ([(yes no) (@ odd? '(1 2 3))])\n  (list yes no))  ; ((1 3) (2))")
   (find (("predicate" "list")) "Scan from the front until the predicate succeeds."
    "The first matching item, or `#f`." "(@ negative? '(2 -3 -5))  ; -3")
   (exists (("predicate" "list" "more-lists ...")) "Try the predicate on successive items, stopping at the first true result."
    "That result, or `#f` when none match." "(@ odd? '(2 4 5))  ; #t")
   (for-all (("predicate" "list" "more-lists ...")) "Test successive items until the predicate returns `#f`."
    "The last result on success, `#f` on failure or `#t` for empty lists." "(@ positive? '(1 2 3))  ; #t")
   (fold-left (("combine" "initial" "list" "more-lists ..."))
    "Accumulate from left to right. The procedure takes the accumulator first, followed by one item from each list."
    "The final accumulator, or the initial value for empty lists." "(@ + 0 '(2 3 4))  ; 9")
   (fold-right (("combine" "initial" "list" "more-lists ..."))
    "Accumulate from right to left. The procedure receives one item from each list followed by the accumulator."
    "The accumulated result." "(@ cons '() '(1 2 3))  ; (1 2 3)")
   (apply (("procedure" "argument ..." "final-list"))
    "Call a procedure with any fixed arguments followed by the elements of the final list as separate arguments."
    "The values returned by the procedure." "(@ + 10 '(1 2 3))  ; 16")
   (sort (("before?" "list")) "Order a list using a two-argument predicate that is true when the first item comes before the second."
    "The sorted list." "(@ < '(4 1 3))  ; (1 3 4)")
   (list-sort (("before?" "list")) "Stably order a list using a two-argument ordering predicate."
    "A sorted list." "(@ > '(4 1 3))  ; (4 3 1)")))

;; Equality variants share the same operation and differ in how they compare.
(for-each
  (lambda (item)
    (let ([name (car item)] [test (cadr item)])
      (document-core!
        (list (list name '(("value" "list"))
                    (string-append "Find the first match using " test ".")
                    "The tail starting at the match, or `#f`." "(@ 'b '(a b c))  ; (b c)")))))
  '((member "`equal?`") (memq "`eq?`") (memv "`eqv?`")))
(for-each
  (lambda (item)
    (document-core!
      (list (list (car item) '(("key" "pairs"))
                  (string-append "Look up a key in a list of pairs using " (cadr item) ".")
                  "The first matching pair, or `#f`." "(@ 'b '((a . 1) (b . 2)))  ; (b . 2)"))))
  '((assoc "`equal?`") (assq "`eq?`") (assv "`eqv?`")))
(for-each
  (lambda (item)
    (document-core!
      (list (list (car item) '(("value" "list"))
                  (string-append "Remove every match using " (cadr item) ".")
                  "A list of the remaining elements." "(@ 'a '(a b a c))  ; (b c)"))))
  '((remove "`equal?`") (remq "`eq?`") (remv "`eqv?`")))

(document-core!
 '((if (("test" "then" "else") ("test" "then"))
    "Evaluate the test once. Only `#f` selects the else branch. Only the chosen branch runs."
    "The selected result, unspecified for a false test with no else." "(@ (> 3 2) 'yes 'no)  ; yes")
   (cond (("[test body ...] ..." "[else fallback ...]"))
    "Test clauses in order and run the first successful one. A final `else` handles the remaining cases."
    "The chosen clause's result, unspecified if no test succeeds." "(@ [(zero? n) 'zero]\n   [(positive? n) 'positive]\n   [else 'negative])")
   (case (("key" "[(datum ...) body ...] ..." "[else fallback ...]"))
    "Evaluate the key once and match it against literal alternatives using `eqv?`. Use unquoted alternatives."
    "The selected clause's result, unspecified if none matches." "(@ 'sat [(sat sun) 'weekend] [else 'weekday])")
   (and (("expression ...")) "Evaluate left to right, stopping at the first `#f`."
    "The last value reached, or `#t` with no expressions." "(@ (pair? items) (car items))")
   (or (("expression ...")) "Evaluate left to right until an expression produces a true value."
    "The first true value, or `#f` if none." "(@ (find odd? '(2 4)) 'missing)  ; missing")
   (not (("value")) "Test whether the value is exactly `#f`. Even the empty list counts as true."
    "`#t` for `#f`, otherwise `#f`." "(@ '())  ; #f")
   (when (("test" "body ...")) "Run the body in order when the test succeeds."
    "The body's last result when run, otherwise unspecified." "(@ (pair? items) (display (car items)))")
   (unless (("test" "body ...")) "Run the body in order when the test produces `#f`."
    "The body's last result when run, otherwise unspecified." "(@ (null? items) (display (car items)))")
   (begin (("expression ...")) "Group expressions so they execute in order. In a definition context, group definitions."
    "The last expression's result in an expression context." "(@ (display \"Ready\") (newline))")
   (let (("([name value] ...)" "body ...") ("loop" "([name initial] ...)" "body ..."))
    "Introduce local names. Each initial value sees the outer scope. Named let also binds a procedure for recursive calls in the body."
    "The last result of the body." "(@ ([x 2] [y 3]) (+ x y))  ; 5")
   (let* (("([name value] ...)" "body ...")) "Bind names from left to right. Later initial values can use earlier names."
    "The body's result." "(@ ([x 2] [y (+ x 3)]) (* x y))  ; 10")
   (letrec (("([name value] ...)" "body ...")) "Give all initializers access to all the names, typically for mutually recursive functions. Avoid reading a value before initialization."
    "The body's result." "(@ ([down (fn [n] (if (zero? n) 0 (down (- n 1))))]) (down 3))")
   (letrec* (("([name value] ...)" "body ...")) "Bind recursive names and initialize them left to right. Later initializers may read earlier values."
    "The body's result." "(@ ([x 2] [y (+ x 3)]) y)  ; 5")
   (let-values (("([(name ...) producer] ...)" "body ..."))
    "Bind the separate values from each producer. Producers see the outer scope."
    "The body's result." "(@ ([(x y) (values 2 3)]) (+ x y))  ; 5")
   (let*-values (("([(name ...) producer] ...)" "body ..."))
    "Bind multiple values in sequence. Later producers can use earlier names."
    "The body's result." "(@ ([(x y) (values 2 3)] [(z) (+ x y)]) z)  ; 5")
   (values (("value ...")) "Pass zero or more results separately. Receive them with `let-values` or `call-with-values`."
    "Exactly the supplied values." "(let-values ([(x y) (@ 2 3)]) (+ x y))  ; 5")
   (call-with-values (("producer" "consumer")) "Call a zero-argument producer and pass its results as arguments to the consumer."
    "The consumer's results." "(@ (fn [] (values 2 3)) +)  ; 5")
   (set! (("name" "value")) "Replace the value of an existing mutable variable."
    "An unspecified value. Read the variable to get the new value." "(let ([x 1]) (@ x 2) x)  ; 2")
   (do (("([name initial step] ...)" "(done? result ...)" "body ..."))
    "Repeat the body until the test succeeds. Each optional step uses the current iteration's bindings."
    "The final result expression's value, unspecified if omitted." "(@ ([i 0 (+ i 1)]) ((= i 3) i))  ; 3")
   (quote (("datum")) "Treat a datum as literal data. A leading apostrophe is shorthand for this form."
    "The datum without evaluating it." "(@ (a b))  ; (a b)")
   (quasiquote (("template")) "Construct data from a template. A comma inserts a value and comma-at splices a list."
    "The template with the indicated substitutions." "(@ (sum ,(+ 1 2)))  ; (sum 3)")
   (parameterize (("([parameter value] ...)" "body ..."))
    "Override parameters for the dynamic extent of the body. Previous settings are restored on exit."
    "The body's results." "(let ([size (make-parameter 12)])\n  (@ ([size 18]) (size)))  ; 18")
   (make-parameter (("initial") ("initial" "convert"))
    "Create a setting. Call it with no arguments to read or with one argument to write. An optional converter processes assigned values."
    "A parameter procedure." "(let ([size (@ 12)]) (size))  ; 12")
   (guard (("(condition clause ...)" "body ..."))
    "Handle exceptions raised by the body with cond-style clauses. Unmatched conditions propagate."
    "The normal result or the matching handler's result." "(@ (e [else 'invalid]) (error 'read-input \"Bad data\"))")
   (assert (("test")) "Require a true result. A false result raises an assertion violation."
    "The successful test's value." "(@ (positive? 4))")
   (error (("who" "message" "irritants ...")) "Raise an error. Identify the operation with a symbol, a string or `#f` and supply a message and any relevant values."
    "Does not return normally." "(@ 'parse \"Expected a number\" input)")
   (dynamic-wind (("before" "body" "after") ("critical?" "before" "body" "after"))
    "Run three zero-argument procedures with entry and exit hooks on continuation jumps. The optional Chez flag runs short hooks in critical sections."
    "The results of the body procedure." "(@ acquire run-work release)")
   (define (("name" "value") ("(name arg ...)" "body ...")) "Bind a value or procedure in Scheme. In .moi files use `def` or `defn`."
    "The named binding." "(@ (double x) (* 2 x))")
   (lambda (("(arg ...)" "body ...")) "Create an anonymous procedure in Scheme. In .moi files use `fn`."
    "A procedure that evaluates the body when called." "(map (@ (x) (* x x)) '(2 3))  ; (4 9)")
   (case-lambda (("[(arg ...) body ...] ...")) "Dispatch a Scheme procedure by argument count. The first matching clause runs."
    "A procedure with multiple call shapes." "(@ [() 0] [(x) x])")
   (define-record-type (("name" "clause ...")) "Declare a Scheme record type. A fields clause describes the data stored in each instance."
    "A record type, constructor, predicate and field operations." "(@ point (fields x y))")
   (define-syntax (("name" "transformer")) "Bind a Scheme macro to its expansion procedure."
    "A syntax binding." "(@ twice (syntax-rules () [(_ x) (* 2 x)]))")
   (syntax-rules (("(literal ...)" "[pattern template] ...")) "Match syntax against patterns in order. Literal names match bindings and ellipses repeat patterns."
    "A hygienic macro transformer." "(define-syntax twice (@ () [(_ x) (* 2 x)]))")))

;; Boolean checks share the same one-argument shape and result type.
(document-core!
  (map (lambda (item) (list (car item) '(("value")) (cadr item) "A boolean." (caddr item)))
    '((null? "Test for the empty list." "(@ '())  ; #t")
      (pair? "Test for a pair. Nonempty lists are pairs." "(@ '(1 2))  ; #t")
      (list? "Test for a finite, proper list ending in the empty list." "(@ '(1 . 2))  ; #f")
      (boolean? "Test for `#t` or `#f`." "(@ 0)  ; #f")
      (symbol? "Test for a symbol, such as a message tag." "(@ 'save)  ; #t")
      (string? "Test for a string." "(@ \"moi\")  ; #t")
      (char? "Test for one character." "(@ #\\a)  ; #t")
      (number? "Test for a numeric value." "(@ 2/3)  ; #t")
      (integer? "Test for a whole number, including inexact whole values." "(@ 3.0)  ; #t")
      (fixnum? "Test whether the value is represented as a machine-sized immediate integer." "(@ 42)  ; #t")
      (real? "Test whether the value is a real number." "(@ 3.5)  ; #t")
      (exact? "Test whether a number has an exact representation." "(@ 1/3)  ; #t")
      (inexact? "Test whether a number is inexact." "(@ 0.5)  ; #t")
      (zero? "Test whether a number is zero." "(@ 0.0)  ; #t")
      (positive? "Test whether a real number is greater than zero." "(@ -2)  ; #f")
      (negative? "Test whether a real number is less than zero." "(@ -2)  ; #t")
      (even? "Test whether an integer is divisible by two." "(@ 4)  ; #t")
      (odd? "Test whether an integer is odd." "(@ 3)  ; #t")
      (vector? "Test for a vector." "(@ '#(1 2))  ; #t")
      (bytevector? "Test for a bytevector." "(@ #vu8(1 2))  ; #t")
      (procedure? "Test whether the value can be called." "(@ list)  ; #t")
      (eof-object? "Test for the end-of-file value returned by a reader." "(@ (read (open-input-string \"\")))  ; #t")
      (char-whitespace? "Test whether a character counts as whitespace." "(@ #\\space)  ; #t")
      (char-numeric? "Test whether a character is a decimal digit." "(@ #\\7)  ; #t"))))
(document-core!
 '((eq? (("a" "b")) "Compare object identity. Useful for symbols and unique objects. Use `=` for numbers and `string=?` for text."
    "A boolean." "(@ 'done 'done)  ; #t")
   (eqv? (("a" "b")) "Compare equivalent atomic values, distinguishing exact and inexact numbers. Compound objects generally compare by identity."
    "A boolean." "(@ 2 2.0)  ; #f")
   (equal? (("a" "b")) "Compare contents recursively, including pairs, strings and vectors." "A boolean." "(@ (list 1 2) '(1 2))  ; #t")
   (+ (("number ...")) "Add all arguments." "Their sum, or zero without arguments." "(@ 2 3 4)  ; 9")
   (- (("number" "more ...")) "Negate one number or subtract the remaining numbers from the first." "The difference." "(@ 10 2 3)  ; 5")
   (* (("number ...")) "Multiply all arguments." "Their product, or one without arguments." "(@ 2 3 4)  ; 24")
   (/ (("number" "more ...")) "Take the reciprocal of one number or divide the first by each remaining number."
    "The quotient. Exact integer inputs can produce an exact fraction." "(@ 3 4)  ; 3/4")
   (= (("number" "more ...")) "Test whether all numbers are numerically equal." "A boolean." "(@ 2 2.0)  ; #t")
   (< (("real" "more ...")) "Test for strictly increasing order." "A boolean." "(@ 1 2 3)  ; #t")
   (> (("real" "more ...")) "Test for strictly decreasing order." "A boolean." "(@ 3 2 1)  ; #t")
   (<= (("real" "more ...")) "Test for nondecreasing order. Useful for inclusive bounds." "A boolean." "(@ 0 0.5 1)  ; #t")
   (>= (("real" "more ...")) "Test for nonincreasing order." "A boolean." "(@ 3 3 1)  ; #t")
   (min (("real" "more ...")) "Select the smallest of one or more real numbers." "The minimum." "(@ 320 480)  ; 320")
   (max (("real" "more ...")) "Select the largest of one or more real numbers." "The maximum." "(@ 0 -12)  ; 0")
   (add1 (("number")) "Add one to a number." "The incremented value." "(@ 4)  ; 5")
   (sub1 (("number")) "Subtract one from a number." "The decremented value." "(@ 4)  ; 3")
   (abs (("real")) "Take the absolute value of a real number." "Its nonnegative magnitude." "(@ -6)  ; 6")
   (div (("x" "y")) "Divide by a nonzero divisor so the paired `mod` remainder is nonnegative."
    "The integer quotient." "(@ -7 3)  ; -3")
   (mod (("x" "y")) "Find the remainder paired with `div`. The divisor must be nonzero."
    "A number from zero up to, but excluding, the absolute divisor." "(@ -7 3)  ; 2")
   (quotient (("integer" "divisor")) "Divide integers and truncate toward zero." "The integer quotient." "(@ -7 3)  ; -2")
   (remainder (("integer" "divisor")) "Find the remainder paired with `quotient`." "Zero or a remainder with the dividend's sign." "(@ -7 3)  ; -1")
   (modulo (("integer" "divisor")) "Reduce an integer modulo a nonzero divisor." "Zero or a remainder with the divisor's sign." "(@ -7 3)  ; 2")
   (round (("real")) "Round to the nearest integer, choosing the even one at a tie." "An integer with the input's exactness." "(@ 5/2)  ; 2")
   (truncate (("real")) "Discard the fractional part toward zero." "An integer with the input's exactness." "(@ -7/2)  ; -3")
   (floor (("real")) "Round down toward negative infinity." "The greatest integer at or below the input." "(@ -7/2)  ; -4")
   (ceiling (("real")) "Round up toward positive infinity." "The smallest integer at or above the input." "(@ 7/2)  ; 4")
   (exact (("number")) "Convert a representable number to its exact value. Round first if you need an integer."
    "An exact number." "(@ 0.5)  ; 1/2")
   (inexact (("number")) "Convert a number to inexact arithmetic." "An inexact number." "(@ 1/2)  ; 0.5")
   (expt (("base" "power")) "Raise the base to the given power." "A number." "(@ 2 8)  ; 256")
   (sqrt (("number")) "Compute the principal square root." "A real or complex number." "(@ 81)  ; 9")
   (sin (("radians")) "Compute the sine of an angle in radians." "The sine." "(@ 0)  ; 0")
   (cos (("radians")) "Compute the cosine of an angle in radians." "The cosine." "(@ 0)  ; 1")
   (atan (("number") ("y" "x")) "Compute the inverse tangent. Supply y and x to preserve the quadrant."
    "An angle in radians for real inputs." "(@ 1 1)")
   (acos (("number")) "Compute the inverse cosine." "An angle in radians for inputs from -1 to 1." "(@ 0)")
   (random (("limit")) "Choose a pseudorandom value below a positive limit."
    "For an integer limit, an integer from zero up to but excluding that limit." "(@ 6)")
   (ash (("integer" "count")) "Shift left by a positive count or right by a negative count, preserving the sign."
    "An exact integer." "(@ 3 2)  ; 12")
   (bitwise-and (("integer ...")) "Combine exact integers by keeping bits set in every argument."
    "An exact integer." "(@ #x3f #x0f)  ; 15")))

(document-core!
 '((string (("character ...")) "Collect characters into a string, in order." "A string." "(@ #\\h #\\i)  ; \"hi\"")
   (make-string (("length") ("length" "fill")) "Allocate a mutable string. Pass a fill character to initialize it."
    "A string of the given length." "(@ 3 #\\x)  ; \"xxx\"")
   (string-length (("text")) "Count characters in a string. A displayed grapheme can contain more than one character."
    "A nonnegative integer." "(@ \"moi\")  ; 3")
   (string-ref (("text" "index")) "Select a character by zero-based index." "A character." "(@ \"moi\" 1)  ; #\\o")
   (substring (("text" "start" "end")) "Copy characters from the start index up to, but excluding, the end index."
    "A string." "(@ \"music\" 1 4)  ; \"usi\"")
   (string-append (("text ...")) "Join strings with no separator." "The concatenated string." "(@ \"Hello\" \" \" \"moi\")  ; \"Hello moi\"")
   (string-copy (("text")) "Copy the characters into an independent string." "A mutable string." "(@ \"moi\")")
   (string-set! (("text" "index" "character")) "Replace one character in a mutable string at a zero-based index."
    "An unspecified value. Changes the string in place." "(let ([s (string-copy \"cat\")]) (@ s 0 #\\b) s)  ; \"bat\"")
   (string=? (("text" "more ...")) "Compare strings character by character, including case." "A boolean." "(@ \"Hi\" \"hi\")  ; #f")
   (string-ci=? (("text" "more ...")) "Compare strings after case folding." "A boolean." "(@ \"Hi\" \"hi\")  ; #t")
   (string<? (("text" "more ...")) "Test whether the strings are in strictly increasing lexicographic order."
    "A boolean." "(@ \"a\" \"b\")  ; #t")
   (string-upcase (("text")) "Convert a string to uppercase." "The uppercase string." "(@ \"moi\")  ; \"MOI\"")
   (string-downcase (("text")) "Convert a string to lowercase." "The lowercase string." "(@ \"MOI\")  ; \"moi\"")
   (string-foldcase (("text")) "Apply Unicode case folding for case-insensitive comparison." "A folded string." "(@ \"MOI\")  ; \"moi\"")
   (string->list (("text")) "Split a string into characters." "A list of characters." "(@ \"hi\")  ; (#\\h #\\i)")
   (list->string (("characters")) "Combine a list of characters." "A string." "(@ '(#\\h #\\i))  ; \"hi\"")
   (string->symbol (("text")) "Intern a string as a symbol. Useful for comparing known names."
    "The symbol with that spelling." "(@ \"save\")  ; save")
   (symbol->string (("symbol")) "Read a symbol's spelling as text." "A string." "(@ 'save)  ; \"save\"")
   (number->string (("number") ("number" "radix") ("number" "radix" "precision"))
    "Write a number as text. The default radix is 10. For integers you can also use 2, 8 or 16."
    "A string representing the number." "(@ 42)  ; \"42\"")
   (string->number (("text") ("text" "radix")) "Parse a numeric string. Optionally select the base for unprefixed input."
    "A number or `#f` for invalid input." "(@ \"ff\" 16)  ; 255")
   (char=? (("character" "more ...")) "Test characters for equality." "A boolean." "(@ #\\a #\\a)  ; #t")
   (char-ci=? (("character" "more ...")) "Test characters for equality ignoring case." "A boolean." "(@ #\\a #\\A)  ; #t")
   (char<=? (("character" "more ...")) "Compare characters in nondecreasing code point order."
    "A boolean." "(@ #\\a #\\m #\\z)  ; #t")
   (char->integer (("character")) "Get a character's Unicode scalar value." "An exact integer." "(@ #\\A)  ; 65")
   (integer->char (("code")) "Convert a valid Unicode scalar value to a character." "A character." "(@ 65)  ; #\\A")
   (string->utf8 (("text")) "Encode a string as UTF-8 bytes." "A bytevector." "(@ \"hi\")  ; #vu8(104 105)")
   (utf8->string (("bytes")) "Decode a UTF-8 bytevector." "A string." "(@ #vu8(104 105))  ; \"hi\"")))

(document-core!
 '((vector (("value ...")) "Store the given values in an indexed sequence." "A vector." "(@ 2 3)  ; #(2 3)")
   (make-vector (("length") ("length" "fill")) "Allocate a vector. When supplied, the same fill value is used in each slot."
    "A mutable vector." "(@ 3 0)  ; #(0 0 0)")
   (vector-length (("vector")) "Count slots in a vector." "A nonnegative integer." "(@ '#(a b c))  ; 3")
   (vector-ref (("vector" "index")) "Read a vector slot using a zero-based index." "The stored element." "(@ '#(a b) 1)  ; b")
   (vector-set! (("vector" "index" "value")) "Replace one slot in a mutable vector using a zero-based index."
    "An unspecified value. Updates the vector in place." "(let ([v (vector 0 1)]) (@ v 1 7) v)  ; #(0 7)")
   (vector-copy (("vector") ("vector" "start" "count")) "Copy the vector or a range specified by its start index and element count."
    "A new vector." "(@ '#(a b c d) 1 2)  ; #(b c)")
   (vector-map (("procedure" "vector" "more-vectors ...")) "Apply the procedure to corresponding elements of equal-length vectors."
    "A vector of results." "(@ abs '#(-1 2))  ; #(1 2)")
   (vector->list (("vector")) "Copy the elements in index order." "A list." "(@ '#(a b))  ; (a b)")
   (list->vector (("list")) "Copy a proper list into an indexed sequence." "A vector." "(@ '(a b))  ; #(a b)")
   (make-bytevector (("length") ("length" "fill")) "Allocate a buffer of bytes. Pass a fill byte to initialize it."
    "A mutable bytevector." "(@ 3 0)  ; #vu8(0 0 0)")
   (bytevector-length (("bytes")) "Measure the size of the buffer in bytes." "A nonnegative integer." "(@ #vu8(1 2))  ; 2")
   (bytevector-u8-ref (("bytes" "index")) "Read one unsigned byte at a zero-based offset."
    "An integer from 0 to 255." "(@ #vu8(4 255) 1)  ; 255")
   (bytevector-u8-set! (("bytes" "index" "byte")) "Write an integer from 0 to 255 at a zero-based byte offset."
    "An unspecified value. Changes the buffer." "(let ([b (make-bytevector 1)]) (@ b 0 7) b)")
   (bytevector-copy! (("source" "source-start" "destination" "destination-start" "count"))
    "Copy the specified number of bytes between buffers. The source and destination may overlap."
    "An unspecified value. Changes the destination." "(@ source 0 destination 4 8)")
   (bytevector->u8-list (("bytes")) "Read all bytes as unsigned integers." "A list of integers from 0 to 255." "(@ #vu8(4 5))  ; (4 5)")
   (make-hashtable (("hash" "equivalent?") ("hash" "equivalent?" "capacity"))
    "Create a lookup table. Keys considered equivalent must have the same hash."
    "An empty mutable hashtable." "(@ string-hash string=?)")
   (make-eq-hashtable (() ("capacity")) "Create a lookup table with `eq?` key comparisons. Useful for symbols."
    "An empty mutable hashtable." "(@)")
   (make-eqv-hashtable (() ("capacity")) "Create a lookup table with `eqv?` key comparisons. Useful for exact integer keys."
    "An empty mutable hashtable." "(@)")
   (hashtable-ref (("table" "key" "default")) "Look up a key without changing the table." "The stored value or the supplied default." "(@ counts 'done 0)")
   (hashtable-set! (("table" "key" "value")) "Insert or replace a mapping in a mutable table."
    "An unspecified value. Changes the table." "(@ counts 'done 3)")
   (hashtable-update! (("table" "key" "procedure" "default")) "Apply a function to the current value or default, then store its result."
    "An unspecified value. Changes the table." "(@ counts 'done add1 0)")
   (hashtable-contains? (("table" "key")) "Check whether a key is present even when its value is `#f`." "A boolean." "(@ counts 'done)")
   (hashtable-delete! (("table" "key")) "Remove the mapping for a key if present." "An unspecified value." "(@ counts 'done)")
   (hashtable-size (("table")) "Count key-value pairs." "A nonnegative integer." "(@ counts)")))

(document-core!
 '((format (("template" "value ..."))
    "Build text from a template. Use ~a for display style and ~s for written Scheme values, supplying one argument per placeholder."
    "A formatted string." "(@ \"~a of ~a complete\" 2 5)  ; \"2 of 5 complete\"")
   (printf (("template" "value ...")) "Print formatted text to the current output port. Use ~a for display style and ~s for written values."
    "An unspecified value. Writes the result." "(@ \"Count = ~a\" 3)")
   (fprintf (("port" "template" "value ...")) "Print formatted text to a specified output port."
    "An unspecified value. Writes the result." "(@ (current-output-port) \"~a\" 3)")
   (display (("value") ("value" "port")) "Write a value for people to read. Strings appear without surrounding quotes. Defaults to the current output port."
    "An unspecified value." "(@ \"Ready\")")
   (write (("value") ("value" "port")) "Write a value in Scheme notation, including string quotes. The port defaults to the current output port."
    "An unspecified value." "(@ '(title \"Today\"))")
   (pretty-print (("value") ("value" "port")) "Write an indented representation of a value. The port defaults to the current output port."
    "An unspecified value." "(@ '(a (b c)))")
   (newline (() ("port")) "Write a line break to the supplied or current output port." "An unspecified value." "(@)")
   (read (() ("port")) "Read one Scheme datum from a textual input port, using the current input port by default."
    "A datum or the end-of-file object." "(@ (open-input-string \"(a b)\"))  ; (a b)")
   (get-line (("port")) "Read a line of text without the line terminator." "A string or the end-of-file object." "(@ (open-input-string \"hello\"))")
   (open-input-string (("text")) "Use a string as the source for text input." "A textual input port." "(read (@ \"42\"))  ; 42")
   (open-output-string (()) "Collect text in memory. Use get-output-string to retrieve it."
    "A textual output port." "(let ([p (@)]) (display \"hi\" p) (get-output-string p))")
   (get-output-string (("port")) "Retrieve the text accumulated by an open-output-string port and reset its buffer."
    "The accumulated string." "(let ([p (open-output-string)]) (display \"hi\" p) (@ p))")
   (current-date (() ("zone-offset")) "Read the current calendar date and time, optionally with a zone offset in seconds east of UTC."
    "A date object." "(@)")
   (date-year (("date")) "Read the calendar year." "An integer year." "(@ (current-date))")
   (date-month (("date")) "Read the calendar month." "An integer from 1 to 12." "(@ (current-date))")
   (date-day (("date")) "Read the day of the month." "An integer from 1 to 31." "(@ (current-date))")
   (date-week-day (("date")) "Read the day of the week." "An integer from 0 for Sunday to 6 for Saturday." "(@ (current-date))")))

(document-core!
 '((suppress-greeting (() ("flag"))
    "Read or set the Chez startup banner preference. Set it to `#t` in a boot file to suppress the greeting before startup. The default is `#f`."
    "The current boolean when read. Setting it cannot erase a banner already printed." "(@ #t)")
   (machine-type (()) "Identify the machine targeted by this Chez runtime."
    "A symbol such as `ta6nt` or `tarm64le`." "(eq? (@) 'ta6nt)")
   (void (()) "Produce the special value used when a procedure has no useful result."
    "The void object." "(if enabled? (refresh) (@))")
   (getenv (("name")) "Look up a process environment variable by its string name."
    "Its string value, or `#f` when unset." "(@ \"MOI_SDK\")")
   (get-process-id (()) "Read the operating system ID of the current process."
    "An integer." "(format \"worker-~a\" (@))")
   (string-hash (("text")) "Hash a string for use with `string=?` in a hashtable."
    "An exact integer hash." "(@ \"Sona\")")
   (string-ci<? (("text" "more ...")) "Compare strings in strictly increasing order ignoring case."
    "A boolean." "(@ \"apple\" \"Banana\")")
   (memp (("predicate" "items")) "Search a list from the front until the predicate succeeds."
    "The list tail starting at that item, or `#f`." "(@ even? '(1 2 3))  ; (2 3)")
   (substq (("replacement" "target" "tree")) "Replace occurrences of target in a pair tree using `eq?` identity."
    "The resulting tree." "(@ 'new 'old '(old (old)))")
   (record-rtd (("record")) "Inspect the type of a non-opaque record instance."
    "The record type descriptor." "(@ task)")
   (path-parent (("path")) "Remove the final component of a pathname without reading the filesystem."
    "A parent path string." "(@ \"music/song.ogg\")")
   (path-last (("path")) "Extract the last component of a pathname."
    "A string including any extension." "(@ \"music/song.ogg\")")
   (file-exists? (("path") ("path" "follow?")) "Check for a filesystem entry. Pass `#f` to test the link itself."
    "A boolean." "(@ \"playlist.m3u\")")
   (delete-file (("path") ("path" "error?")) "Remove a file. In Chez, pass `#t` to raise an exception on failure."
    "A success flag by default. With `error?` true the result is unspecified." "(@ temp-path)")
   (rename-file (("old-path" "new-path")) "Move a filesystem entry to a new name. An existing destination may be replaced."
    "An unspecified value on success." "(@ temp-path final-path)")
   (open-input-file (("path") ("path" "options")) "Open a file for reading. Close the returned port when finished."
    "An input port." "(def in (@ \"tracks.txt\"))")
   (close-input-port (("port")) "Release an input port after its last read."
    "No useful value." "(@ in)")
   (call-with-output-file (("path" "procedure") ("path" "procedure" "options"))
    "Open a file, call the procedure with its output port and close it on normal return. By default the file must be new."
    "The values returned by the procedure." "(@ path (fn [out] (display title out)))")
   (write-char (("character") ("character" "port")) "Write one character to the given output port or current output."
    "No useful value." "(@ #\\newline out)")
   (with-output-to-string (("thunk")) "Run a zero-argument procedure with its current output directed to a string."
    "The captured text." "(@ (fn [] (display 42)))")
   (make-time (("type" "nanoseconds" "seconds")) "Construct a time using a clock type and separate fractional and whole seconds."
    "A time object." "(@ 'time-utc 0 3600)")
   (time-second (("time")) "Read the whole-seconds component of a time object."
    "An exact integer." "(@ (date->time-utc (current-date)))")
   (date->time-utc (("date")) "Convert a calendar date with its zone offset to UTC."
    "A UTC time object." "(@ (current-date))")
   (time-utc->date (("time") ("time" "zone-offset")) "Convert UTC time to a calendar date. Supply seconds east of UTC or omit the offset for local time."
    "A date object." "(@ (make-time 'time-utc 0 0) 0)")
   (make-date (("nanoseconds" "second" "minute" "hour" "day" "month" "year")
               ("nanoseconds" "second" "minute" "hour" "day" "month" "year" "zone-offset"))
    "Construct a calendar date. The month starts at 1. The optional time zone offset is in seconds east of UTC."
    "A date object." "(@ 0 0 0 12 1 1 2026 0)")))
