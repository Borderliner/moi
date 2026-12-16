// Development host only. Keep the monotonic startup clock independent of
// SDL initialization and sample resident memory only on an explicit request.
#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#else
#include <sys/resource.h>
#endif

static Uint64 trace_start, trace_rate, trace_heap;
static void trace_begin(void) {
    trace_start = SDL_GetPerformanceCounter();
    trace_rate = SDL_GetPerformanceFrequency();
    trace_heap = 0;
}
static Uint64 moi_trace(int field) {
    if (field == 0) {
        Uint64 ticks = SDL_GetPerformanceCounter() - trace_start;
        return (ticks / trace_rate) * 1000000 + (ticks % trace_rate) * 1000000 / trace_rate;
    }
    if (field == 2) return trace_heap;
#ifdef _WIN32
    PROCESS_MEMORY_COUNTERS counters = {0};
    if (GetProcessMemoryInfo(GetCurrentProcess(), &counters, sizeof(counters)))
        return counters.PeakWorkingSetSize / 1024;
#else
    struct rusage usage;
    if (getrusage(RUSAGE_SELF, &usage) == 0) {
#ifdef MOI_MACOS
        return usage.ru_maxrss / 1024;
#else
        return usage.ru_maxrss;
#endif
    }
#endif
    return 0;
}
