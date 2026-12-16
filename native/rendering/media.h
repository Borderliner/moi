#pragma once
#include <SDL3/SDL.h>

char *moi_asset_path(const char *name);
typedef struct MoiMedia MoiMedia;
MoiMedia *moi_media_create(SDL_Renderer *renderer);
void moi_media_select(MoiMedia *state);
void moi_media_destroy(MoiMedia *state);
void moi_media_init(SDL_Renderer *renderer);
void moi_media_clear(void);
void moi_media_register(void);

// Renderer-owned LRU. A put consumes the surface, even on error. Use a
// colon-prefixed key for derived textures so no asset path can collide.
SDL_Texture *moi_white_texture(void);
SDL_Texture *moi_texture_find(const char *key);
SDL_Texture *moi_texture_put(const char *key, SDL_Surface *surface);
SDL_Texture *moi_gradient(const double *spec, int count);
