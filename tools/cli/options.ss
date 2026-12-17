;; Accept both documented GNU spellings and existing -Target/-HostOnly clients.
(define commands '(help docs tools emulator setup doctor prepare clean new migrate fmt lint lsp publish search info check
                  build package deps add update remove run test dev profile restart stop inspect preview repl))
(define suite-flags
  '(build build-only signed require-gpu measure-paint fields viewport scroll studio expect-keyboard
    background application library cinema network workloads compare-renderers battery sync-probe
    system-trace physical))
(define suite-values
  '(service runs app baseline candidate metric percentile max-ratio pattern hertz budget))
(define flags
  (append suite-flags '(check dry-run cache dev json release host-only pick reset disabled selected from-054 from-055 offline write-lock
                        restore scheme checkout publish warm-framework legacy prepare-only headless)))
(define values-needed
  (append suite-values '(suite registry kind project sha256 format target renderer seconds output serial name site flavor
                         editor expression speed width height theme radius font-size id source repository version)))
(define (key-name name)
  (define k (string->symbol (string-downcase name)))
  (case k [(prepareonly) 'prepare-only] [(hostonly) 'host-only] [(dryrun) 'dry-run] [(fontsize) 'font-size]
          [(projectpath) 'project] [(rawscheme) 'scheme] [else k]))
(define opts
  (let loop ([args (command-line-arguments)] [pos '()] [acc '()])
    (cond
      [(null? args)
       (ensure (<= (length pos) 2) "Too many arguments. Run moi help.")
       (let ([act (if (null? pos) 'help (key-name (car pos)))])
         (ensure (memq act commands) "Unknown command ~a. Run moi help." act)
         (cons (cons 'action act) (cons (cons 'input (and (= 2 (length pos)) (cadr pos))) acc)))]
      [(member (car args) '("--help" "-h")) '((action . help))]
      [(starts? (car args) "-")
       (let* ([arg (car args)] [k (key-name (drop arg (if (starts? arg "--") 2 1)))])
         (ensure (not (assq k acc)) "Duplicate option ~a" arg)
         (cond [(memq k flags) (loop (cdr args) pos (cons (cons k #t) acc))]
               [(memq k values-needed)
                (ensure (pair? (cdr args)) "Missing value for ~a" arg)
                (loop (cddr args) pos (cons (cons k (cadr args)) acc))]
               [else (fail "Unknown option ~a. Run moi help." arg)]))]
      [else (loop (cdr args) (append pos (list (car args))) acc)])))
(define (option k . defaults)
  (cond [(assq k opts) => cdr] [else (and (pair? defaults) (car defaults))]))
(define action (option 'action))
(define input (option 'input))
(define (choice k choices . defaults)
  (let ([v (apply option k defaults)])
    (and v (begin (ensure (member (string-downcase v) choices) "Invalid ~a. Use ~a." k (join choices ", "))
                  (string-downcase v)))))
(define targets '("windows" "linux" "macos" "arm64-v8a" "x86_64"))
(define requested (choice 'target targets))
(define target (cond [(or (option 'host-only) (eq? action 'test) (and (eq? action 'check) (not requested)))
                      (if windows? "windows" "host")]
                     [else (or requested "arm64-v8a")]))
(define desktop? (member target '("windows" "linux" "macos" "host")))
(define development? (or (eq? action 'dev) (and (eq? action 'profile) input)))
(define release? (or (option 'release) (eq? action 'package)))
(define flavor (option 'flavor))
(define kind (choice 'kind '("native" "ui" "scheme")))
(define package-format (choice 'format '("aab" "apk" "library")))
(define output (and (option 'output) (absolute (option 'output))))
(define (bounded k lo hi integer?)
  (let ([n (string->number (option k))])
    (ensure (and (real? n) (<= lo n hi) (or (not integer?) (fixnum? n))) "~a must be between ~a and ~a" k lo hi)
    n))
(define (validate-options)
  (for-each (lambda (item)
    (let ([k (car item)])
      (when (eq? action 'docs)
        (ensure (memq k '(action input)) "Use moi docs [topic] without options."))
      (when (or (memq k suite-flags) (memq k suite-values)
                (and (eq? action 'test) (memq k '(source registry))))
        (ensure (and (eq? action 'test) (option 'suite)) "Use --~a with test --suite NAME." k))
      (ensure (or (and (eq? action 'tools) (equal? input "package-examples") (eq? k 'dry-run))
                  (and (not (eq? action 'clean)) (not (memq k '(cache dry-run))))
                  (and (memq k '(action target cache dry-run input)) (not input)))
              "Unexpected ~a argument ~a. Run moi help." action k))) opts)
  (for-each (lambda (rule)
    (when (option (car rule))
      (ensure (memq action (cdr rule)) "Use --~a with ~a." (car rule) (cdr rule))))
    '((write-lock build) (offline check deps build run package test)
      (flavor check build run test deps package add update remove) (suite test) (from-054 migrate) (from-055 migrate) (headless emulator) (prepare-only emulator) (check fmt lint) (scheme repl) (dev add) (kind new) (name new) (id new)
      (json inspect search info) (registry search info add update test) (sha256 add update)
      (project add remove update tools) (source tools test) (repository tools) (version tools) (publish tools) (checkout tools) (legacy tools) (warm-framework tools) (format package) (host-only setup doctor prepare) (release build prepare package)))
  (when (option 'write-lock) (ensure (and input (not desktop?)) "Use --write-lock with an Android project build"))
  (when flavor
    (ensure (and (namespace? flavor) (<= (len flavor) 32) (not (option 'suite)) (not (equal? package-format "library")))
            "Use --flavor with a project and a lowercase distribution name.")
    (executable! flavor))
  (ensure (not (and (option 'from-054) (option 'from-055))) "Choose either --from-054 or --from-055.")
  (ensure (not (and requested (option 'host-only))) "Choose either --target or --host-only.")
  (when (eq? action 'package)
    (ensure (and package-format (or (not desktop?) (equal? package-format "library")))
            "Use --format library or specify apk or aab with an Android target."))
  (when (and requested (memq action '(build run dev prepare doctor setup check profile))
             desktop? (not (equal? target host)))
    (fail "~a desktop builds require a ~a host." target target))
  (choice 'renderer '("default" "gpu" "software"))
  (choice 'site '("call" "definition" "painter"))
  (choice 'editor '("code" "zed"))
  (choice 'theme '("day" "night" "high-contrast"))
  (for-each (lambda (args) (when (option (car args)) (apply bounded args)))
            '((seconds 1 3600 #t) (speed 0.01 1 #f) (width 1 8192 #t) (height 1 8192 #t)
              (radius 0 8192 #f) (font-size 1 1024 #f))))
