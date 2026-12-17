#include "moi_plugin.h"

// Also exercise native linkage and detect contamination in stripped libraries.
static void init(SDL_Window *window) {
    (void)window;
    SDL_Log("sample-grove-native");
}
const MoiPluginV2 moi_sample_grove_plugin = { .init = init };
