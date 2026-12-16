#include "moi_plugin.h"

typedef struct { int (*add)(int, int); } Arithmetic;
static const Arithmetic *functions;
static int answer(void) {
    if (moi_provider_find("test.arithmetic", 1, sizeof(Arithmetic)) ||
        moi_provider_find("test.arithmetic", 2, sizeof(Arithmetic) + 1) ||
        moi_provider_find("test.absent", 2, sizeof(Arithmetic))) return -1;
    return functions ? functions->add(19, 23) : -1;
}
static void start(SDL_Window *window) {
    (void)window;
    functions = moi_provider_find("test.arithmetic", 2, sizeof(Arithmetic));
    moi_plugin_bind("calculator_answer", (void *)answer);
}
const MoiPluginV2 moi_calculator_plugin = { .init = start };
