#pragma once
#include <SDL3/SDL.h>

// Same native-endian doubles as pack-state in (moi canvas). Valid for
// the duration of a synchronous FFI call only.
typedef struct {
    double a, b, c, d, tx, ty, alpha;
    double left, top, right, bottom, blend;
} MoiPaint;

void moi_geometry_init(SDL_Renderer *renderer);
void moi_geometry_register(void);
bool moi_blit_region(const MoiPaint *paint, SDL_Texture *texture, float x, float y,
                     float width, float height, int tint, float u, float v, float right, float bottom);
bool moi_blit(const MoiPaint *paint, SDL_Texture *texture, float x, float y,
              float width, float height, int tint);
