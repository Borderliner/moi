#include "moi_playback.h"

static int closes;
static const MoiPlaybackHostV1 *host;
static double command(int op, const char *path, double value) {
    switch (op) {
    case MOI_PLAYBACK_LOAD: return path && *path && value != 0;
    case MOI_PLAYBACK_STATE: return MOI_PLAYBACK_PAUSED;
    case MOI_PLAYBACK_POSITION: return 12.5;
    case 101: return value + 1;
    default: return 0;
    }
}
static int display(SDL_Renderer *renderer, const SDL_FRect *rect) {
    return renderer && rect->w > 0;
}
static void close_media(void) { ++closes; }
static int check_host(void) {
    if (!host->pick || !host->window || host->gain() != 1) return -1;
#ifdef __ANDROID__
    if (!host->resolve || host->resolve(NULL, 0, MOI_DOCUMENT_RETAIN)) return -1;
#else
    if (host->resolve) return -1;
#endif
    if (host->extension(MOI_PLAYBACK_POSITION, "", 0) != 0) return -1;
    return closes * 100 + (int)host->extension(101, "", 41);
}
static void start(SDL_Window *window) {
    (void)window;
    host = moi_playback_host_v1();
    moi_plugin_bind("test_provider_check", (void *)check_host);
}
static const MoiPlaybackV1 playback = {command, display, close_media};
const MoiPluginV1 moi_test_provider_plugin = {.init = start, .playback = &playback};
