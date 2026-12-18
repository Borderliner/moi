(define capabilities
  (obj "capabilities"
       (obj "positionEncoding" "utf-16"
            "textDocumentSync" (obj "openClose" #t "change" 1 "save" #t)
            "completionProvider" (obj "triggerCharacters" '#("." "/"))
            "codeActionProvider" (obj "codeActionKinds" '#("refactor.rewrite"))
            "executeCommandProvider" (obj "commands" '#("moi.replaceLive" "moi.undoLive" "moi.history" "moi.motion"))
            "hoverProvider" #t "definitionProvider" #t "referencesProvider" #t
            "signatureHelpProvider" (obj "triggerCharacters" '#(" " "("))
            "documentFormattingProvider" #t)
       "serverInfo" (obj "name" "moi")))

(define (serve input output)
  (define shutdown? #f)
  (define (send . args)
    (rpc-write output (apply obj "jsonrpc" "2.0" args)))
  (define (publish uri items)
    (send "method" "textDocument/publishDiagnostics"
          "params" (obj "uri" uri "diagnostics" (list->vector items))))
  (define (diagnose b)
    (let ([path (buffer-path b)])
      (when (equal? "moi" (path-extension path))
        (publish (path->uri path)
          (map (lambda (issue)
                 (obj "range" (span b (issue-from issue) (issue-to issue))
                      "severity" 1 "source" "moi" "message" (issue-message issue)))
               (diagnostics b))))))
  (define (refresh)
    (reset-index!)
    (vector-for-each diagnose (hashtable-values opened)))
  (define (update! path text)
    ;; Opening a module to read its documentation normally changes no names.
    ;; Reuse its indexed buffer instead of re-expanding every open document
    ;; before the editor can request a hover. Unsaved libraries can change
    ;; the meaning of imports in other files and still require a refresh.
    (let* ([old (guard (e [else #f]) (get-buffer path))]
           [same? (and old (equal? text (buffer-text old)))]
           [b (if same? old (read-buffer path text))])
      (hashtable-set! opened path b)
      (if (and (not same?) (or (library-form b) (and old (library-form old))))
          (refresh)
          (begin (reset-index!) (diagnose b)))))
  (define (request name params)
    (define doc (get params "textDocument"))
    (define uri (get doc "uri"))
    (define path (and uri (uri->path uri)))
    (case name
      [(initialize) capabilities]
      [(textDocument/codeAction) (live-actions path params)]
      [(workspace/executeCommand)
       (let ([result (execute-live-action params)])
         (send "method" "window/showMessage" "params" (obj "type" 3 "message" result))
         result)]
      [(shutdown) (set! shutdown? #t) 'null]
      [(exit) (exit (if shutdown? 0 1))]
      [(textDocument/didOpen) (update! path (get doc "text"))]
      [(textDocument/didChange)
       (update! path
         (fold-left change-text (buffer-text (get-buffer path))
                    (vector->list (get params "contentChanges"))))]
      [(textDocument/didSave workspace/didChangeWatchedFiles)
       (hashtable-clear! files)
       (refresh)]
      [(textDocument/didClose)
       (let ([b (hashtable-ref opened path #f)])
         (hashtable-delete! opened path)
         (hashtable-delete! files path)
         (publish uri '())
         ;; Discard the closed buffer. Only an overlay that differs from
         ;; disk can change an importer's view of this library on close.
         (if (and b (guard (e [else #f])
                      (if (file-regular? path)
                          (equal? (buffer-text b) (source-text path))
                          (not (library-form b)))))
             (reset-index!)
             (refresh)))]
      [(textDocument/completion textDocument/definition textDocument/signatureHelp
        textDocument/hover textDocument/references textDocument/formatting moi/expand)
       (let* ([orig (get-buffer path)] [text (buffer-text orig)] [b (repair orig)]
              [pos (and (get params "position") (offset-of text (get params "position")))])
         (case name
           [(textDocument/completion) (completions b pos)]
           [(textDocument/definition) (definition-at b pos)]
           [(textDocument/references) (references b pos (get params "context" "includeDeclaration"))]
           [(textDocument/hover) (hover b pos)]
           [(textDocument/signatureHelp) (signatures b pos)]
           [(moi/expand) (or (expansion b pos) 'null)]
           [(textDocument/formatting)
            (if (or (pair? (buffer-errors orig)) (not (equal? "moi" (path-extension path)))) '#()
                (let ([new (format-buffer orig)])
                  (if (equal? new text) '#()
                      (vector (obj "range" (span b 0 (string-length text)) "newText" new)))))]))]
      [else 'unsupported]))
  (let loop ()
    (let ([msg (rpc-read input)])
      (unless (eof-object? msg)
        (let ([id (get msg "id")] [method (get msg "method")])
          (guard (e [else
                     (if id
                         (send "id" id "error" (obj "code" -32603 "message" (message e)))
                         (fprintf (current-error-port) "moi: ~a: ~a~%" method (message e)))])
            (let ([result (request (string->symbol method) (get msg "params"))])
              (when id
                (if (eq? result 'unsupported)
                    (send "id" id "error" (obj "code" -32601 "message" method))
                    (send "id" id "result" result))))))
        (loop)))))
