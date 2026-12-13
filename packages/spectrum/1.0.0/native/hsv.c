#include "moi_plugin.h"

// The Scheme boundary accepts degrees and percentages. Return packed sRGB.
static int hsv(int h, int s, int v) {
    double value = v / 100.0;
    double chroma = value * s / 100.0;
    double base = value - chroma;
    double f = (h % 60) / 60.0;
    double x = chroma * ((h / 60) % 2 ? 1 - f : f);
    double r = 0, g = 0, b = 0;
    switch (h / 60) {
        case 0: r = chroma; g = x; break;
        case 1: r = x; g = chroma; break;
        case 2: g = chroma; b = x; break;
        case 3: g = x; b = chroma; break;
        case 4: r = x; b = chroma; break;
        case 5: r = chroma; b = x; break;
    }
    return ((int)((base + r) * 255 + .5) << 16) |
           ((int)((base + g) * 255 + .5) << 8) | (int)((base + b) * 255 + .5);
}

static void start(SDL_Window *window) {
    (void)window;
    moi_plugin_bind("spectrum_hsv", (void *)hsv);
}
const MoiPluginV1 moi_spectrum_plugin = { .init = start };
