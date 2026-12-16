;; Resolve only named SDK guides. The caller's directory can contain its own docs.
(define guides
  (append
    '(("agents" . "tools/starter/AGENTS.md")
      ("package-agents" . "tools/templates/package-agents.md"))
    (map (lambda (name)
           (cons (if (equal? name "README.md") "index" (stem name))
                 (under root (path "docs" name))))
         (filter (lambda (name) (and (ends? name ".md") (file? (path "docs" name))))
                 (names "docs")))))

(define (guide-title file)
  (call-with-input-file file
    (lambda (port)
      (let ([line (get-line port)])
        (if (and (string? line) (starts? line "# ")) (trim (drop line 2)) (leaf file))))))

(cond
  [input
   (let ([guide (assoc (string-downcase input) guides)])
     (ensure guide "Unknown guide ~s. Run moi docs to list topics." input)
     (display (text (cdr guide))))]
  [else
   (printf "moi ~a  ~a\n" (sdk-version root) root)
   (printf "Read a guide with moi docs TOPIC. Start with moi docs index.\n")
   (printf "See docs/, examples/ and scheme/ under the SDK directory above.\n\n")
   (for-each (lambda (g) (printf "  ~a  ~a\n" (car g) (guide-title (cdr g)))) guides)])
