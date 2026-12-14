(list . (symbol) @context . (symbol) @name
  (#match? @context "^(def|defn|defview|defevent|defstruct|defmodel|define|define-syntax)$")) @item
(list . (symbol) @context . (list . (symbol) @name)
  (#eq? @context "define")) @item
