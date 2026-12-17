#pragma once
#include <SDL3/SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef __ANDROID__
void moi_text_clear(void);
#endif
// ARGB8888, premultiplied on desktop and straight from Android Bitmap.getPixels.
// The foreground applies to ordinary glyphs. Color fonts keep their own ink.
SDL_Surface *moi_render_text(const char *utf8, const char *font_file, int pixels, int weight, int foreground);
bool moi_measure_text(const char *utf8, const char *font_file, int pixels, int weight, double *out);
// Pixel width and height followed by the leading and trailing x of each
// UTF-16 code unit. The caller maps grapheme breaks onto this shaped line.
bool moi_text_stops(const char *utf8, const char *font_file, int pixels, int units, double *out);

#ifdef __cplusplus
}
#endif
