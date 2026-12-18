#include <scheme.h>
#include "plugin_manager.h"
#include "../runtime/events.h"

// The generated file contains only validated package identities, contract
// names and versions. Normalize old callbacks without casting struct layouts.
static MoiPluginV2 adapt_v1(const MoiPluginV1 *p) {
    return (MoiPluginV2){ .init = p->init, .active = p->active, .event = p->event,
        .redraw = p->redraw, .draw = p->draw, .reset = p->reset, .close = p->close };
}

static bool declares(const MoiPluginV2 *plugin, const char *name, Uint32 version) {
    if (!plugin->providers) return false;
    for (size_t i = 0; i < plugin->provider_count; ++i) {
        const MoiProvider *p = &plugin->providers[i];
        if (p->name && p->table && p->size && p->version == version && !SDL_strcmp(name, p->name))
            return true;
    }
    return false;
}

#include "plugins.inc"

static bool ready;
static size_t active;
static bool polling;
static SDL_AtomicInt repaint;

void moi_plugin_request_redraw(void) {
    if (SDL_CompareAndSwapAtomicInt(&repaint, 0, 1)) moi_wake();
}

bool moi_plugins_polling(void) { return polling; }

bool moi_plugins_prepare(void) {
    const char *invalid = load_plugins();
    if (invalid) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "moi: invalid provider table in %s", invalid);
        return false;
    }
    ready = true;
    return true;
}

const void *moi_provider_find(const char *name, Uint32 version, size_t minimum_size) {
    if (!ready || !name || !version) return NULL;
    for (size_t i = 0; i < SDL_arraysize(plugins); ++i) {
        const MoiPluginV2 *plugin = &plugins[i];
        for (size_t j = 0; j < plugin->provider_count; ++j) {
            const MoiProvider *p = &plugin->providers[j];
            if (version == p->version && !SDL_strcmp(name, p->name))
                return p->size >= minimum_size ? p->table : NULL;
        }
    }
    return NULL;
}

void moi_plugin_bind(const char *name, void *function) {
    Sforeign_symbol(name, function);
}

void moi_plugins_init(SDL_Window *window) {
    moi_plugin_bind("moi_provider_find", (void *)moi_provider_find);
    for (size_t i = 0; i < SDL_arraysize(plugins); ++i) {
        if (plugins[i].redraw) polling = true;
        if (plugins[i].init) plugins[i].init(window);
        ++active;
    }
}

void moi_plugins_active(bool foreground) {
    for (size_t i = 0; i < active; ++i)
        if (plugins[i].active) plugins[i].active(foreground);
}

bool moi_plugins_event(const SDL_Event *event) {
    for (size_t i = 0; i < active; ++i)
        if (plugins[i].event && plugins[i].event(event)) return true;
    return false;
}

bool moi_plugins_redraw(void) {
    bool requested = SDL_SetAtomicInt(&repaint, 0) != 0;
    for (size_t i = 0; i < active; ++i)
        if (plugins[i].redraw && plugins[i].redraw()) requested = true;
    return requested;
}

void moi_plugins_draw(SDL_Renderer *renderer) {
    for (size_t i = 0; i < active; ++i)
        if (plugins[i].draw) plugins[i].draw(renderer);
}

void moi_plugins_reset(void) {
    for (size_t i = 0; i < active; ++i)
        if (plugins[i].reset) plugins[i].reset();
}

void moi_plugins_close(void) {
    while (active) {
        const MoiPluginV2 *plugin = &plugins[--active];
        if (plugin->close) plugin->close();
    }
    polling = false;
    SDL_SetAtomicInt(&repaint, 0);
    ready = false;
}
