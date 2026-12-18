;; Distribution is orthogonal to target and build mode. Resolve exactly one
;; graph, before opening any package or starting child processes.
(define flavor-fields
  '("name" "id" "idSuffix" "version" "versionCode" "linkScheme" "fileTypes" "renderer" "executable"
    "windowsIcon" "macosIcon" "androidIcon" "androidReleaseExclude" "androidOptimization"
    "dependencies" "plugins" "assets" "values" "publicEnv" "signing" "androidRepositories" "androidTargetSdk"))
(define (validate-flavor! name f)
  (define (layer! layer)
    (validate-android-optimization! layer)
    (for-each (lambda (k) (ensure (json:object? (ref layer k empty)) "Expected ~a map in ~a" k name))
              '("dependencies" "values" "publicEnv"))
    (for-each package-name! (array layer "plugins"))
    (when (has? layer "assets")
      (let ([dir (ref layer "assets")])
        (ensure (and (nonempty? dir) (not (string-ci=? "assets" (car (split (slashes dir) "/")))))
                "Put flavor assets outside the shared assets directory in ~a" name)))
    (for-each (lambda (k)
      (when (has? layer k) (ensure (token? (ref layer k) "_") "Invalid ~a in ~a" k name)))
      '("idSuffix" "signing"))
    (when (ref layer "signing")
      (ensure (not (starts? (string-upcase (cat (ref layer "signing") "_")) "MOI_PUBLIC_"))
              "Signing variables must be outside the MOI_PUBLIC_ namespace"))
    (for-each (lambda (k)
      (for-each (lambda (p)
        (ensure (and (token? (car p) "_-") (nonempty? (cdr p))
                     (or (equal? k "values")
                         (and (starts? (cdr p) "MOI_PUBLIC_") (token? (cdr p) "_"))))
                "Use string values and MOI_PUBLIC_* variables for public client configuration in ~a" name))
        (json:members (ref layer k empty)))) '("values" "publicEnv")))
  (ensure (and (namespace? name) (<= (len name) 32)) "Invalid flavor name ~a" name)
  (executable! name)
  (validate-keys f (append flavor-fields '("targets" "debug" "release")) name)
  (ensure (and (pair? (array f "targets")) (for-all (lambda (t) (member t targets)) (array f "targets")))
          "Provide supported CLI targets for flavor ~a" name)
  (distinct! (array f "targets"))
  (layer! f)
  (for-each (lambda (key)
    (let ([mode (ref f key empty)]) (validate-keys mode flavor-fields key) (layer! mode))) '("debug" "release")))
(define (distribution c name t)
  (let ([f (ref (ref c "flavors" empty) name)])
    (ensure f "Unknown flavor ~a. Check flavors in moi.json." name)
    (ensure (or (not t) (member t (array f "targets"))) "Flavor ~a does not support target ~a" name t)
    f))
(define (merge-pins shared extra)
  (for-each (lambda (k) (ensure (not (has? shared k)) "Duplicate pin ~a across distribution layers" k)) (keys extra))
  (apply obj (append (json:members shared) (json:members extra))))
(define (flavored-config dir c name t mode)
  (let* ([f (distribution c name t)] [override (ref f mode empty)]
         [base (without c "flavors")]
         [settings (fold-left
           (lambda (acc layer)
             (fold-left (lambda (obj p)
               (let ([k (car p)] [v (cdr p)])
                 (cond [(equal? k "dependencies") (with obj k (merge-pins (ref obj k empty) v))]
                       [(equal? k "androidOptimization")
                        (with obj k (fold-left (lambda (settings pair) (with settings (car pair) (cdr pair)))
                                               (ref obj k empty) (json:members v)))]
                       [(member k '("values" "publicEnv" "plugins" "assets" "idSuffix" "targets" "debug" "release" "signing")) obj]
                       [else (with obj k v)])))
               acc (json:members layer)))
           base (list f override))]
         [field (lambda (k default) (ref override k (ref f k default)))]
         [suffix (field "idSuffix" #f)]
         [result (validate-project dir
                   (if suffix (with settings "id" (cat (ref settings "id") "." suffix)) settings))]
         [providers (append (array f "plugins") (array override "plugins"))]
         [public (fold-left
           (lambda (values layer)
             (let ([literals (ref layer "values" empty)] [vars (ref layer "publicEnv" empty)])
               (fold-left (lambda (v k)
                 (let ([var (ref vars k)])
                   (ensure (not (and var (has? literals k))) "Duplicate public setting ~a" k)
                   (with v k (or (if var (env var) (ref literals k))
                                 (fail "Set ~a for flavor ~a (~a)" var name mode)))))
                 values (append (keys literals) (keys vars)))))
           empty (list f override))])
    (distinct! providers)
    (for-each (lambda (n)
      (let ([p (ref (ref result "dependencies" empty) n)])
        (ensure (and p (not (or (ref p "testOnly") (ref p "dev"))))
                "Flavor ~a needs a runtime pin for plugin ~a" name n))) providers)
    (let ([folder (field "assets" #f)])
      (when folder (ensure (and (nonempty? folder) (dir? (under dir folder))) "Missing flavor asset folder for ~a" name)))
    (with (with (with (with result "plugins" (list->vector providers))
                         "flavorAssets" (field "assets" #f))
                  "signing" (field "signing" #f))
          "distribution" (obj (cons "flavor" name) (cons "mode" mode) (cons "values" public)))))
(define (flavor-tag) (if flavor (cat "-" flavor) ""))
