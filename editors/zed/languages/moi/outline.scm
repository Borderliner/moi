(list "(" . (symbol) @context . [(comment) (block_comment)]* . (symbol) @name
  (#match? @context "^(def|defsignal|defcomputed|defn|defview|defmemo|defevent|defstruct|defmodel|define|define-syntax)$")) @item
(list "(" . (symbol) @context . (list . (symbol) @name)
  (#eq? @context "define")) @item
