#pragma once
#include <SDL3/SDL.h>

#ifdef __cplusplus
extern "C"
#endif
SDL_Surface *moi_render_text(const char *utf8, const char *font_file, int pixels);
