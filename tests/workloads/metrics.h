// Compiled only in the throwaway SDK copy made by moi test --suite workloads.
#include <stdio.h>
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#else
#include <sys/resource.h>
#endif

static Uint64 bench_start, bench_chez, bench_heap, bench_frame;
static Uint64 bench_init, bench_window, bench_renderer;
#ifdef __ANDROID__
#include <android/trace.h>
static void bench_section(const char *label) {
    if (*label) ATrace_beginSection(label);
    else ATrace_endSection();
}
#else
static void bench_section(const char *label) { (void)label; }
#endif

#ifdef BENCH_SYNC
static Uint64 bench_flush, bench_submit, bench_wait;
#endif
// Deliver a burst of 12 touch samples at 5 ms intervals through the
// normal SDL queue. Render speed must not determine release velocity.
static int bench_swipe(double x, double y) {
    int w, h;
    if (!SDL_GetWindowSize(window, &w, &h) || !w || !h) return 0;
    Uint64 start = SDL_GetTicksNS() - SDL_MS_TO_NS(60);
    for (int i = 0; i <= 13; ++i) {
        SDL_Event e;
        SDL_zero(e);
        int step = SDL_min(i, 12);
        e.type = i == 0 ? SDL_EVENT_FINGER_DOWN : i == 13 ? SDL_EVENT_FINGER_UP : SDL_EVENT_FINGER_MOTION;
        e.tfinger.windowID = SDL_GetWindowID(window);
        e.tfinger.touchID = 1;
        e.tfinger.fingerID = 1;
        e.tfinger.timestamp = start + SDL_MS_TO_NS(step * 5);
        float px, py;
        if (!SDL_RenderCoordinatesToWindow(renderer, (float)x, (float)y - 10 * step, &px, &py)) return 0;
        e.tfinger.x = px / w;
        e.tfinger.y = py / h;
        if (!SDL_PushEvent(&e)) return 0;
    }
    return 1;
}
static SDL_AtomicInt probe_pending;
static Uint32 probe_event;
static SDL_TimerID probe_timer;
static Uint64 probe_sent, probe_dispatch, probe_present;
static Uint32 SDLCALL send_probe(void *unused, SDL_TimerID id, Uint32 delay) {
    (void)unused; (void)id; (void)delay;
    SDL_Event e;
    SDL_zero(e);
    e.type = probe_event;
    probe_sent = SDL_GetPerformanceCounter();
    SDL_SetAtomicInt(&probe_pending, 1);
    SDL_PushEvent(&e);
    return 0;
}
static void bench_idle(void) {
    probe_event = SDL_RegisterEvents(1);
    probe_timer = SDL_AddTimer(2537, send_probe, NULL);
}
static bool bench_received(const SDL_Event *e) {
    if (!probe_event || e->type != probe_event || !SDL_GetAtomicInt(&probe_pending)) return false;
    probe_dispatch = SDL_GetPerformanceCounter();
    return true;
}
static bool bench_capture;
static void bench_snapshot(void) { bench_capture = true; }
static void bench_readback(void) {
    if (!bench_capture) return;
    bench_capture = false;
    char file[1024];
#ifdef _WIN32
    const char *path = ".";
#else
    const char *path = SDL_GetAndroidExternalStoragePath();
#endif
    SDL_snprintf(file, sizeof(file), "%s/calendar.png", path);
    SDL_Surface *surface = SDL_RenderReadPixels(renderer, NULL);
    if (!surface || !SDL_SavePNG(surface, file)) SDL_Log("Snapshot failed: %s", SDL_GetError());
    SDL_DestroySurface(surface);
}
#ifdef _WIN32
static Uint64 bench_visible;
static void bench_shown(void) {
    FILETIME created, exited, kernel, user, now;
    GetSystemTimePreciseAsFileTime(&now);
    if (GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) {
        Uint64 start = ((Uint64)created.dwHighDateTime << 32) | created.dwLowDateTime;
        Uint64 end = ((Uint64)now.dwHighDateTime << 32) | now.dwLowDateTime;
        if (end > start) bench_visible = (end - start) / 10000;
    }
}
#endif
static Uint64 bench_clock(int field) {
    switch (field) {
    case 1: return bench_chez;
    case 2: return bench_heap;
    case 3: return bench_frame;
    case 6: return bench_init;
    case 7: return bench_window;
    case 8: return bench_renderer;
#ifdef BENCH_SYNC
    case 9: return bench_flush;
    case 10: return bench_submit;
    case 11: return bench_wait;
#endif
#ifdef _WIN32
    case 5: return bench_visible;
#endif
    case 4: {
#ifdef _WIN32
        PROCESS_MEMORY_COUNTERS counters = {0};
        if (GetProcessMemoryInfo(GetCurrentProcess(), &counters, sizeof(counters)))
            return counters.PeakWorkingSetSize / 1024;
#else
        struct rusage usage;
        if (getrusage(RUSAGE_SELF, &usage) == 0) return usage.ru_maxrss;
#endif
        return 0;
    }
    default:
        return (Uint64)((SDL_GetPerformanceCounter() - bench_start) *
                        (1000000.0 / SDL_GetPerformanceFrequency()));
    }
}
static void bench_emit(const char *line) {
#ifdef _WIN32
    FILE *file = NULL;
    if (fopen_s(&file, "frames.log", "a") == 0) {
        fprintf(file, "%s\n", line);
        fclose(file);
    }
#else
    // Fast scrolling and GPU probes can both exceed logcat's burst limit.
    // Keep the frame records local to the temporary app until collection.
    char file[1024];
    SDL_snprintf(file, sizeof(file), "%s/frames.log", SDL_GetAndroidExternalStoragePath());
    FILE *stream = fopen(file, SDL_strncmp(line, "START ", 6) ? "a" : "w");
    if (!stream) abort();
    fprintf(stream, "%s\n", line);
    fclose(stream);
    if (!SDL_strncmp(line, "DONE ", 5) || !SDL_strncmp(line, "FRAME touch ", 12))
        SDL_Log("WORKLOAD %s", line);
#endif
}
static void bench_quit(void) {
    char result[96];
    if (probe_timer && probe_present) {
        double us = 1000000.0 / SDL_GetPerformanceFrequency();
        SDL_snprintf(result, sizeof(result), "WAKE %.0f %.0f",
                     (probe_dispatch - probe_sent) * us, (probe_present - probe_sent) * us);
        bench_emit(result);
    }
    SDL_snprintf(result, sizeof(result), "BACKEND %s", SDL_GetRendererName(renderer));
    bench_emit(result);
    SDL_SetAtomicInt(&stopping, 1);
}
