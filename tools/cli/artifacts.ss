(define (machine! b key)
  (cond
    [(equal? key "windows-x64")
      (let ([off (u32 b 60)])
        (ensure (and (= #x5a4d (u16 b 0)) (= #x4550 (u32 b off)) (= #x8664 (u16 b (+ off 4))))
                "Expected an x64 DLL"))]
    [(starts? key "macos-")
     ;; Require a thin, little-endian Mach-O dynamic library for this CPU.
     (ensure (and (>= (bytevector-length b) 32) (= (u32 b 0) #xfeedfacf)
                  (= (u32 b 4) (if (equal? key "macos-arm64") #x100000c #x1000007))
                  (= (u32 b 12) 6)) "Wrong Mach-O library for ~a" key)]
    [else
      (ensure (and (= #x464c457f (u32 b 0)) (= #x0102 (u16 b 4)) (= 3 (u16 b 16))
                   (= (if (equal? key "android-arm64-v8a") 183 62) (u16 b 18))) "Wrong ELF machine for ~a" key)]))
(define (tar-member file src limit)
  ;; List the exact requested name before extracting it to stdout. Only
  ;; regular files may be selected, never directories, links or duplicates.
  (let* ([tar (exe "tar")]
         [listing (filter nonempty? (split (replace (capture tar "-tvf" file src) "\r" "") "\n"))]
         [entry (and (= 1 (length listing)) (car listing))]
         [parts (and entry (filter nonempty? (split entry " ")))]
         [length-field (and parts (list-ref parts (if (or windows? mac?) 4 2)))]
         [n (and length-field (string->number length-field))])
    (ensure (and entry (starts? entry "-") (ends? entry (cat " " src)) (fixnum? n) (<= 0 n limit))
            "Invalid or duplicate native member ~a" src)
    (scratch work (lambda (d)
      (let ([tmp (path d "member")])
        (ensure (and (zero? (wait-job (spawn (list tar "-xOf" file src) tmp) 1)) (= (size tmp) n))
                "Cannot extract ~a" src)
        (limited tmp limit))))))
(define (extract! archive dir key)
  (define sha (string-downcase (ref archive "sha256")))
  (define url (ref archive "url"))
  (define file (path sdk "moi-cache/artifacts" sha))
  (define data (verified-download url file sha (* 256 mib)))
  (define zip (and (ends? url ".zip") (zip-index data)))
  (for-each (lambda (p)
    (let* ([src (car p)] [out (cdr p)] [binary? (starts? out "runtime/")]
           [dest (if binary? (under plugins (path "runtime" target (leaf out))) (under dir out))]
           [limit (* (if binary? 256 8) mib)]
           [b (if zip (zip-read data (assoc src zip) limit)
                  (tar-member file src limit))])
      (when binary? (machine! b key))
      (no-clobber dest)
      (save dest b))) (json:members (ref archive "files"))))
;; Only this ABI 1 adapter knows about the old descriptor's reserved slot.
;; ABI 2 tables can implement any versioned service, including several per plugin.
(define (write-plugin-table names key)
  (define (native name) (ref (plugin-spec libs name) "native"))
  (define (symbol name) (cat "moi_" (replace name "-" "_") "_plugin"))
  (define entries (map native names))
  (define available (map contract-id (flat-map provided entries)))
  (define (declaration name n)
    (format "extern const MoiPluginV~d ~a;" (ref n "abi") (symbol name)))
  (define (entry name n index)
    (define p (format "plugins[~d]" index))
    (define id (symbol name))
    (define legacy? (eqv? (ref n "abi") 1))
    (define required (append (contracts n "needs")
                             (contracts (ref (ref n "targets") key) "needs")))
    (for-each (lambda (item)
      (ensure (member (contract-id item) available)
              "Missing provider ~a required by ~a on ~a. Import a matching provider."
              (contract-id item) name key)) required)
    (append
      (list (format "    ~a = ~a;" p (if legacy? (cat "adapt_v1(&" id ")") id)))
      (if (ref n "role")
          (list (format "    static MoiProvider legacy~d;" index)
                (format "    legacy~d = (MoiProvider){ \"moi.playback\", 1, ~a.playback, sizeof(MoiPlaybackV1) };" index id)
                (format "    ~a.providers = &legacy~d; ~a.provider_count = 1;" p index p))
          '())
      (list (format "    if (~a.provider_count != ~d) return \"~a\";" p (length (provided n)) name))
      (map (lambda (item)
             (format "    if (!declares(&~a, \"~a\", ~d)) return \"~a\";" p (car item) (cdr item) name))
           (provided n))))
  (write-lines (path plugins "plugins.inc")
    (append (opt (exists (lambda (n) (ref n "role")) entries) "#include \"moi_playback.h\"")
            (map declaration names entries)
            (list (format "static MoiPluginV2 plugins[~d];" (length names))
                  "static const char *load_plugins(void) {")
            (apply append (map entry names entries (iota (length names))))
            '("    return NULL;" "}"))))

;; Old (moi playback) combined both libraries. Resolve only that import
;; against the SDK snapshot, respecting explicit pins and the normal hash
;; checks. Never write these implicit dependencies into the user's project.
(define (stage-plugins!)
  (define ns (selected "plugin:"))
  (define (stage!)
    (when (module? "playback")
      (let ([items (array (read-json (path root "registry/registry-v1.json")) "packages")])
        (for-each
          (lambda (name)
            (unless (file? (path libs (cat name ".moi-package.json")))
              (let ([item (find (lambda (e) (and (equal? (ref e "name") name)
                                                (equal? (ref e "version") (if mac? "0.2.0" "0.1.0")))) items)])
                (ensure item "Missing compatibility package ~a" name)
                (expand-libraries (or project libs)
                  (obj (cons name (apply obj (map (lambda (k) (cons k (ref item k)))
                                                  '("source" "version" "sha256"))))) libs)))
            (set! ns (cons name ns)))
          '("moi-playback" "moi-metadata"))))
    (stage-selected! (sorted (unique ns)))
    (write-notices!))
  (if (and (module? "playback") (not libs))
      (scratch (under root "build/packages")
        (lambda (d) (set! libs d) (stage!) (set! libs #f)))
      (stage!)))

(define (stage-selected! ns)
  (define key (platform target))
  (define permissions '())
  (remove-tree (safe! plugins))
  (when (pair? ns)
    (plugin-set! libs ns key)
    (for-each (lambda (name)
      (let* ([spec (plugin-spec libs name)] [n (ref spec "native")] [t (ref (ref n "targets") key)]
             [src (path libs ".native" name)] [dir (path plugins name)]
             [files (source-list (walk src) (if desktop? host "android") t)])
        (set! permissions (append permissions (array n "permissions")))
        (when (ref n "role")
          (ensure (member "moi-playback" ns) "~a requires (moi-playback) or (moi playback)" name))
        (for-each (lambda (s)
          (let ([dest (if (or desktop? (member (ext s) '("c" "h"))) (under dir (leaf s))
                          (under plugins (path ".platform" s)))])
            (no-clobber dest) (copy (path src s) dest))) files)
        (ensure (exists (lambda (f) (member (ext f) '("c" "cpp" "m"))) (names dir))
                "~a requires implementation sources for ~a" name key)
        (when (has? t "systemLibraries") (write-lines (path dir "system.txt") (array t "systemLibraries")))
        (when (has? t "frameworks") (write-lines (path dir "frameworks.txt") (array t "frameworks")))
        (for-each (lambda (a) (extract! a dir key)) (append (array n "shared") (array t "archives")))
        (when (has? t "links") (write-lines (path dir "links.txt") (array t "links")))
        (for-each (lambda (p)
          (write-lines (path dir (cat (car p) ".def"))
                       (append (list (cat "LIBRARY " (car p)) "EXPORTS") (vector->list (cdr p)))))
          (json:members (ref t "exports" empty))))) ns)
    (write-lines (path plugins "packages.txt") ns)
    (write-lines (path plugins "permissions.txt") (sorted (unique permissions)))
    (write-plugin-table ns key)))
