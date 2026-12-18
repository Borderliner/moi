;; Projects opt in with concrete MIME types and lowercase extensions.
;; Keep generated XML, C literals and desktop metadata free of metacharacters.
(define (validate-file-types! types)
  (ensure (and (json:object? types) (<= (length (keys types)) 128))
          "fileTypes must map at most 128 MIME types to extensions.")
  (for-each
    (lambda (mime)
      (let ([parts (split mime "/")] [suffixes (ref types mime)])
        (ensure (and (= 2 (length parts)) (<= (len mime) 120)
                     (equal? mime (string-downcase mime))
                     (for-all (lambda (s) (and (token? s ".+-") (alnum? (string-ref s 0)))) parts))
                "Use a concrete lowercase MIME type in fileTypes: ~a" mime)
        (ensure (and (vector? suffixes) (<= 1 (vector-length suffixes) 32)
                     (for-all (lambda (s) (and (token? s "") (<= (len s) 16)
                                               (equal? s (string-downcase s)))) (vector->list suffixes)))
                "Use lowercase alphanumeric extensions without dots for ~a" mime)))
    (keys types))
  (ensure (<= (length (file-extensions types)) 512) "Use at most 512 distinct file extensions."))
(define (file-mimes types) (sorted (keys types)))
(define (file-extensions types)
  (sorted (unique (apply append (map (lambda (k) (array types k)) (keys types))))))
(define (file-intent types)
  (if (null? (keys types)) ""
    (cat "            <intent-filter>\n"
         "                <action android:name=\"android.intent.action.VIEW\" />\n"
         "                <category android:name=\"android.intent.category.DEFAULT\" />\n"
         "                <data android:scheme=\"content\" />\n"
         (apply cat (map (lambda (mime) (format "                <data android:mimeType=\"~a\" />\n" mime))
                         (file-mimes types)))
         "            </intent-filter>\n")))
(define (file-header types id)
  (if (null? (keys types)) ""
    (cat "#define MOI_FILE_APP \"" id "\"\n"
         "#define MOI_FILE_EXTENSIONS \"" (join (file-extensions types) ";") "\"\n"
         "#define MOI_FILE_MIMES \"" (join (file-mimes types) ";") ";\"\n")))
(define (file-plist types)
  (define (strings key vs)
    (cat "<key>" key "</key><array>"
         (apply cat (map (lambda (v) (cat "<string>" v "</string>")) vs)) "</array>\n"))
  (if (null? (keys types)) ""
    (cat "<key>CFBundleDocumentTypes</key><array><dict>\n"
         "<key>CFBundleTypeName</key><string>Supported documents</string>\n"
         "<key>CFBundleTypeRole</key><string>Viewer</string>\n"
         "<key>LSHandlerRank</key><string>Alternate</string>\n"
         (strings "CFBundleTypeExtensions" (file-extensions types))
         (strings "CFBundleTypeMIMETypes" (file-mimes types))
         "</dict></array>\n")))
