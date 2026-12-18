#pragma once
#include <SDL3/SDL.h>
#include "moi_plugin_v1.h"  // Source compatibility for existing descriptors.

// A package owns its immutable tables for the lifetime of the app.
// Version identifies a contract revision, independent of the package version.
typedef struct {
    const char *name;
    Uint32 version;
    const void *table;
    size_t size;
} MoiProvider;

#define MOI_PROVIDER(name, version, table) { (name), (version), &(table), sizeof(table) }

// Optional callbacks run on the SDL thread. Events and renderers are borrowed.
typedef struct {
    void (*init)(SDL_Window *window);
    void (*active)(bool foreground);
    bool (*event)(const SDL_Event *event);
    bool (*redraw)(void);
    void (*draw)(SDL_Renderer *renderer);
    void (*reset)(void);
    void (*close)(void);
    const MoiProvider *providers;
    size_t provider_count;
} MoiPluginV2;

#ifdef __cplusplus
extern "C" {
#endif

// All tables are available before init. Lookup returns NULL for missing,
// incompatible or undersized tables. Call providers on their documented thread.
const void *moi_provider_find(const char *name, Uint32 version, size_t minimum_size);
// Call from a producer thread after publishing a frame. Calls coalesce.
// Omit the redraw callback to let the host sleep when no events are pending.
#define MOI_PLUGIN_REDRAW_WAKE 1
void moi_plugin_request_redraw(void);
// Publish a foreign procedure during init. Prefix names with your package.
void moi_plugin_bind(const char *name, void *function);
// Resolve a validated relative asset name. Release the result with SDL_free.
char *moi_asset_path(const char *name);

#ifdef __cplusplus
}
#endif
