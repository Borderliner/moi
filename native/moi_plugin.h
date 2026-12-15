#pragma once
#include <SDL3/SDL.h>

// ABI 1. Plugins are built with the host. A NULL callback opts out.
// The SDL thread owns these callbacks. Never retain borrowed events or renderers.
typedef struct {
    void (*init)(SDL_Window *window);
    void (*active)(bool foreground);
    bool (*event)(const SDL_Event *event);
    bool (*redraw)(void);
    void (*draw)(SDL_Renderer *renderer);
    void (*reset)(void);
    void (*close)(void);
    const struct MoiPlaybackV1 *playback;
} MoiPluginV1;

// Publish a foreign procedure during init. Prefix names with your package.
#ifdef __cplusplus
extern "C"
#endif
void moi_plugin_bind(const char *name, void *function);
