#include "rendering/media.h"

// Four header doubles followed by normalized offsets and RGBA byte values.
// Keep a small raster independent of the destination size. All backends use
// exactly the same samples, including the software renderer after device loss.
SDL_Texture *moi_gradient(const double *spec, int count) {
    if (count < 2 || count > 16) {
        SDL_SetError("Invalid gradient stop count");
        return NULL;
    }
    static const char digits[] = "0123456789abcdef";
    char key[4 + 2 * (4 + 16 * 5) * sizeof(double)] = ":g:";
    const Uint8 *bytes = (const Uint8 *)spec;
    size_t size = (4 + 5*count) * sizeof(double);
    for (size_t i = 0; i < size; ++i) {
        key[3 + 2*i] = digits[bytes[i] >> 4];
        key[4 + 2*i] = digits[bytes[i] & 15];
    }
    SDL_Texture *texture = moi_texture_find(key);
    if (texture) return texture;

    int shape = (int)spec[0];
    double angle = spec[3], dx = SDL_cos(angle), dy = SDL_sin(angle);
    double span = SDL_fabs(dx) + SDL_fabs(dy);
    int w = !shape && SDL_fabs(dx) < 1e-10 ? 2 : 256;
    int h = !shape && SDL_fabs(dy) < 1e-10 ? 2 : 256;
    SDL_Surface *surface = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_RGBA32);
    if (!surface) return NULL;
    for (int j = 0; j < h; ++j) {
        Uint8 *pixel = (Uint8 *)surface->pixels + j*surface->pitch;
        for (int i = 0; i < w; ++i, pixel += 4) {
            double u = (double)i / (w-1), v = (double)j / (h-1);
            double x = u - spec[1], y = v - spec[2], t;
            if (shape == 1) {
                t = SDL_sqrt(x*x + y*y) / spec[3];
            } else if (shape == 2) {
                t = (SDL_atan2(y, x) - angle) / (2 * SDL_PI_D);
                t -= SDL_floor(t);
            } else {
                t = 0.5 + ((u - 0.5)*dx + (v - 0.5)*dy) / span;
            }
            const double *a = spec + 4;
            for (int k = 2; k < count && t > a[5]; ++k) a += 5;
            double f = SDL_clamp((t-a[0])/(a[5]-a[0]), 0, 1);
            for (int k = 0; k < 4; ++k)
                pixel[k] = (Uint8)(0.5 + a[1+k] + (a[6+k] - a[1+k])*f);
        }
    }
    return moi_texture_put(key, surface);
}
