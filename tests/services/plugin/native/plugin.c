#include "moi_plugin.h"
extern int add_two(int);
static void start(SDL_Window *window) {
    if (window) moi_plugin_bind("test_plugin_answer", (void *)add_two);
}
const MoiPluginV1 moi_test_plugin_plugin = { .init = start };
