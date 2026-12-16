#include <scheme.h>
#include "plugins/plugins.h"
#include "plugins.inc"

static int active;

void moi_plugin_bind(const char *name, void *function) {
    Sforeign_symbol(name, function);
}

void moi_plugins_init(SDL_Window *window) {
    for (int i = 0; i < SDL_arraysize(plugins); ++i) {
        if (plugins[i]->init) plugins[i]->init(window);
        ++active;
    }
}

void moi_plugins_active(bool foreground) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->active) plugins[i]->active(foreground);
}

bool moi_plugins_event(const SDL_Event *event) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->event && plugins[i]->event(event)) return true;
    return false;
}

bool moi_plugins_redraw(void) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->redraw && plugins[i]->redraw()) return true;
    return false;
}

void moi_plugins_draw(SDL_Renderer *renderer) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->draw) plugins[i]->draw(renderer);
}

void moi_plugins_reset(void) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->reset) plugins[i]->reset();
}

void moi_plugins_close(void) {
    while (active) {
        const MoiPluginV1 *plugin = plugins[--active];
        if (plugin->close) plugin->close();
    }
}

const struct MoiPlaybackV1 *moi_plugins_playback(void) {
    for (int i = 0; i < active; ++i)
        if (plugins[i]->playback) return plugins[i]->playback;
    return NULL;
}
