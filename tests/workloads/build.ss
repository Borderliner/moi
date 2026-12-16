;; Instrument a disposable copy of tracked sources. Keep local edits, and
;; never add the recorder, signing keys or fixture media to an app checkout.
(define clone (tmp "sdk"))
(define (patch file from to)
  (let ([s (text file)]) (ensure (find-at s from) "Missing fixture anchor ~s in ~a" from file)
    (save file (replace s from to))))
(define (instrument)
  (define main (path clone "native/runtime/main.c"))
  (define java-dir (path clone "platforms/android/app/src/main/java/org/moi/scheme"))
  (define files (ok "git" "ls-files" "-z" "--" "platforms" "native" "scheme" "tools" "registry" "assets"
                    "LICENSE" "UNICODE-LICENSE.txt" "moi" "moi.cmd"))
  (for-each (lambda (f) (copy (under root f) (under clone f))) (filter nonempty? (split files "\x0;")))
  (copy "tests/workloads/trace.sls" (path clone "tools/production/moi/private/trace.sls"))
  (copy "tests/workloads/metrics.h" (path clone "native/runtime/metrics.h"))
  (patch main "static int handled;"
         "static int handled;\n#include \"metrics.h\"")
  (patch main "BIND(moi_log);"
         "BIND(bench_section); BIND(bench_clock); BIND(bench_emit); BIND(bench_quit); BIND(bench_snapshot); BIND(bench_idle); BIND(bench_swipe); BIND(moi_log);")
  (patch main "SDL_AddEventWatch(lifecycle, NULL);"
         "bench_init = bench_clock(0); SDL_AddEventWatch(lifecycle, NULL);")
  (patch main "const char *choice = SDL_GetHint"
         "bench_window = bench_clock(0); const char *choice = SDL_GetHint")
  (patch main "moi_canvas_init(window, renderer);"
         "bench_renderer = bench_clock(0); moi_canvas_init(window, renderer);")
  (when phone?
    (patch (path clone "platforms/android/host.cmake") "main PRIVATE log)"
           "main PRIVATE log android)")
    (patch (path clone "platforms/android/app/src/main/AndroidManifest.xml") "<activity android:name="
           "<profileable android:shell=\"true\"/>\n        <activity android:name="))
  (patch main "while (SDL_PollEvent(&e)) {"
         "while (SDL_PollEvent(&e)) {\n        if (bench_received(&e)) return 5;")
  (patch main "bool ok = SDL_RenderPresent(renderer);"
         "bench_readback();\n    bench_section(\"moi present\");\n    bool ok = SDL_RenderPresent(renderer);\n    bench_section(\"\");\n    if (ok && probe_dispatch && !probe_present) probe_present = SDL_GetPerformanceCounter();")
  (patch main "int main(int argc, char **argv) {"
         "int main(int argc, char **argv) {\n    bench_start = SDL_GetPerformanceCounter();")
  (patch main "Sscheme_init(fatal_chez);"
         "bench_chez = bench_clock(0); Sscheme_init(fatal_chez);")
  (patch main "Sbuild_heap(NULL, register_api);"
         "Sbuild_heap(NULL, register_api); bench_heap = bench_clock(0);")
  (patch main "presented = true;"
         "presented = true; bench_frame = bench_clock(0);")
  (patch main "SDL_Log(\"moi: cannot show window: %s\", SDL_GetError());"
         "SDL_Log(\"moi: cannot show window: %s\", SDL_GetError());\n        else bench_shown();")
  (when (option 'sync-probe)
    (patch main "#include \"metrics.h\""
           "#define BENCH_SYNC\n#include \"metrics.h\"")
    (patch main "bool ok = SDL_RenderPresent(renderer);"
           "SDL_GPUDevice *device = SDL_GetGPURendererDevice(renderer);\n    Uint64 a = bench_clock(0);\n    if (!device || !SDL_FlushRenderer(renderer)) abort();\n    Uint64 b = bench_clock(0);\n    bool ok = SDL_RenderPresent(renderer);\n    Uint64 c = bench_clock(0);\n    if (!ok || !SDL_WaitForGPUIdle(device)) abort();\n    bench_flush = b - a;\n    bench_submit = c - b;\n    bench_wait = bench_clock(0) - c;")
    (patch (path clone "tools/production/moi/private/trace.sls") "(set! previous now)"
           "(note! (format \"SYNC ~a ~a ~a ~a\" phase (sample 9) (sample 10) (sample 11)))\n        (set! previous now)"))
  (when (option 'battery)
    (copy "tests/workloads/IdleSampler.java" (path java-dir "IdleSampler.java"))
    (patch (path java-dir "MoiActivity.java") "super.onCreate(state);"
           "super.onCreate(state); new IdleSampler(this);")
    (patch main "static void moi_wait(int ms) {"
           "#include <jni.h>\nstatic SDL_AtomicInt cap, waits;\nJNIEXPORT jint JNICALL Java_org_moi_scheme_IdleSampler_waitLimit(JNIEnv *env, jclass cls, jint limit) {\n    (void)env; (void)cls;\n    if (limit) {\n        SDL_SetAtomicInt(&cap, limit);\n        SDL_SetAtomicInt(&waits, 0);\n    }\n    return SDL_GetAtomicInt(&waits);\n}\nstatic void moi_wait(int ms) {\n    int limit = SDL_GetAtomicInt(&cap);\n    if (limit) ms = SDL_min(ms, limit);\n    SDL_AddAtomicInt(&waits, 1);")))
(define (prepare-app name)
  (define proj (tmp name))
  (define example (path root "examples" name))
  (define src (path proj "main.ss"))
  (define cfg (without (read-json (path example "moi.json")) "linkScheme"))
  (write-json (path proj "moi.json")
    (fold-left (lambda (o field) (with o (car field) (cdr field))) cfg
      (list (cons "id" (bench-id name)) '("version" . "0.1.0") '("versionCode" . 1) '("executable" . "Workload"))))
  (for-each (lambda (n)
    (let ([from (path example n)] [to (path proj n)])
      (cond [(dir? from) (copy-tree from to)] [(file? from) (copy from to)])))
    '("assets" "day" "folio" "sona" "icon.png" "icon.ico"))
  (copy (cat "tests/workloads/" name ".ss") src)
  (when (option 'battery) (patch src "(m:with-effects s (m:after 'open .35))" "s"))
  (when (equal? name "tally")
    (let ([entry (path proj "tally/report.moi")])
      (copy (path example "main.moi") entry)
      (patch entry "(import" "(library (tally report) (export make-report view update count-words) (import")
      (patch entry "(view/run (make-report) update view)" ")")))
  (when (equal? name "folio")
    (save (path proj "bench/scroll.sls")
      "(library (bench scroll) (export offset) (import (chezscheme)) (define offset (make-parameter 0)))")
    (let ([view (path proj "folio/view.moi")] [list-view "(view/lazy-column 'notes (list->vector items) note-id card 106)"])
      (patch view "(open folio/model)" "(open bench/scroll) (open folio/model)")
      (patch view "(view/memo 'notes items" "(view/memo 'notes (cons (offset) items)")
      (patch view list-view (cat "(view/scroll-to (offset) (offset) " list-view ")"))))
  (when (equal? name "sona")
    (copy-tree (path example "tests/fixtures") (path proj "tests/fixtures"))
    (copy-tree (path example "tests/media") (path proj "assets"))
    (patch (path proj "sona/app.moi") "(export run-sona)"
           "(export run-sona update)")
    (patch (path proj "sona/app.moi") "(canvas/window-size! 1040 762)"
           "(canvas/window-size! 390 720)"))
  (for-each (lambda (renderer)
    (let* ([file (path results (cat name "-" renderer ".log"))]
           [argv (append (list scheme "--script" (path clone "tools/moi.ss") "build" proj "--target"
                               (if phone? abi "windows") "--release")
                         (if (equal? renderer "app") '() (list "--renderer" renderer)))])
      (ensure (zero? (execute argv file "" #t)) "Workload build failed. See ~a" file)
      (let ([artifact (built (replace (text file) "\r" ""))])
        (save (path results (cat name "-" renderer ".bytes")) (number->string (size artifact)))
        (if phone? (copy artifact (path proj (cat renderer ".apk"))) (unzip artifact (path proj renderer))))))
    (renderers name)))
