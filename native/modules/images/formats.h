#pragma once
#include <SDL3/SDL.h>

// GIF frames are borrowed from a bounded cache until the next decode.
// The caller owns the SVG surface.
SDL_Surface *moi_decode_svg(const char *path, int width, int height);
SDL_Surface *moi_decode_gif(const char *path, double seconds, bool repeat,
                            int *index, int *count, double *duration);
void moi_formats_clear(void);
