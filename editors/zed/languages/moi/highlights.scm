["(" ")" "[" "]"] @punctuation.bracket
[(comment) (block_comment) (directive)] @comment
(number) @number
(character) @constant
(boolean) @boolean
(string) @string
(escape_sequence) @string.escape
(symbol) @variable
(list . (symbol) @function)
((symbol) @constant (#match? @constant "^:"))
((symbol) @property (#match? @property "^[^ ]+\\.[^ ]+$"))
(list . (symbol) @keyword
  (#match? @keyword "^(library|import|export|rename|prefix|only|except|if|let\\*?|cond|when|case|unless|bind|fields|if-let|when-let|fn|->>?|as->|def|defn|defstruct|defmodel|defview|defevent|define|lambda|define-syntax)$"))
(list . (symbol) @_declaration . (symbol) @function
  (#match? @_declaration "^(defn|defview|defevent)$"))
(list . (symbol) @_declaration . (symbol) @type
  (#match? @_declaration "^(defstruct|defmodel)$"))
