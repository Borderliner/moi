// Test-only, included from main.c. Do not log, sample memory or read pixels
// in the measured interval. Retain the slow first frame of each transition.
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#else
#include <sys/resource.h>
#endif

static Uint64 started_at, last_swap, tick_rate;
static double first_ms, samples[4][1024];
static int phase, counts[4], shot;

static void profile_begin(void) {
    started_at = SDL_GetPerformanceCounter();
    tick_rate = SDL_GetPerformanceFrequency();
    last_swap = 0;
    phase = -1;
    shot = 0;
    SDL_zeroa(counts);
}

static void profile_frame(void) {
    Uint64 now = SDL_GetPerformanceCounter();
    if (!last_swap) first_ms = (now - started_at) * 1000.0 / tick_rate;
    else if (phase >= 0 && phase < 4 && counts[phase] < 1024)
        samples[phase][counts[phase]++] = (now - last_swap) * 1000.0 / tick_rate;
    last_swap = now;
}

static int SDLCALL compare_ms(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static void profile_mark(int value) {
    phase = value;
    if (value == 4) {
        Uint64 peak = 0;
#ifdef _WIN32
        PROCESS_MEMORY_COUNTERS counters = {0};
        if (GetProcessMemoryInfo(GetCurrentProcess(), &counters, sizeof(counters)))
            peak = counters.PeakWorkingSetSize / 1024;
#else
        struct rusage usage;
        if (getrusage(RUSAGE_SELF, &usage) == 0) peak = usage.ru_maxrss;
#endif
        SDL_Log("moi: BENCH %s %.3f %" SDL_PRIu64, SDL_GetRendererName(renderer), first_ms, peak);
        for (int i = 0; i < 4; ++i) {
            int n = counts[i];
            if (!n) continue;
            SDL_qsort(samples[i], n, sizeof(double), compare_ms);
            SDL_Log("moi: PHASE %d %d %.3f %.3f %.3f", i, n, samples[i][(n-1)/2],
                    samples[i][(95*n-1)/100], samples[i][n-1]);
        }
    } else if (value == 5 || value == 6) {
        shot = value;
    } else if (value == 7) {
        SDL_Log("moi: BENCH DONE");
        SDL_SetAtomicInt(&stopping, 1);
    }
}

static void profile_capture(void) {
    if (!shot) return;
    char path[1024];
#ifdef _WIN32
    const char *dir = ".";
#else
    const char *dir = SDL_GetAndroidInternalStoragePath();
#endif
    SDL_snprintf(path, sizeof(path), "%s/%s.png", dir, shot == 5 ? "calendar" : "editor");
    SDL_Surface *surface = SDL_RenderReadPixels(renderer, NULL);
    if (!surface || !SDL_SavePNG(surface, path)) SDL_Log("moi: capture failed: %s", SDL_GetError());
    SDL_DestroySurface(surface);
    shot = 0;
}
