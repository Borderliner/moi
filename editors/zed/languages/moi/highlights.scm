["(" ")" "[" "]"] @punctuation.bracket
[(comment) (block_comment) (directive)] @comment
(number) @number
(character) @constant
(boolean) @boolean
(string) @string
(escape_sequence) @string.escape
(symbol) @variable

; Scheme parses both delimiters as lists. Only parentheses start a call.
; In particular, [count event] and [name value] contain ordinary identifiers.
(list "(" . (symbol) @function
  (#not-match? @function "^(def|defsignal|defcomputed|defn|defview|defmemo|defevent|defstruct|defmodel|fn)$"))
((symbol) @constant (#match? @constant "^:"))
((symbol) @property (#match? @property "^[^ ]+\\.[^ ]+$"))
(list "(" . (symbol) @keyword
  (#match? @keyword "^(library|import|open|export|rename|prefix|only|except|if|let\\*?|cond|when|case|unless|bind|fields|if-let|when-let|fn|->>?|as->|def|defsignal|defcomputed|defn|defstruct|defmodel|defview|defmemo|defevent|define|lambda|define-syntax)$"))
(list "(" . (symbol) @_declaration . [(comment) (block_comment)]* . (symbol) @function
  (#match? @_declaration "^(defn|defview|defmemo|defevent)$"))
(list "(" . (symbol) @_declaration . [(comment) (block_comment)]* . (symbol) @type
  (#match? @_declaration "^(defstruct|defmodel)$"))
