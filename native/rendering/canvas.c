#include "rendering/canvas.h"
#include "input/ui.h"
#include "rendering/geometry.h"
#include <scheme.h>

static SDL_Window *window;
static SDL_Renderer *renderer;
static bool responsive;
static float scale, width, height;
static struct {
    SDL_Window *window;
    SDL_Renderer *renderer;
    bool responsive;
    float scale, width, height;
} saved;

SDL_Renderer *moi_canvas_renderer(void) { return renderer; }

// The secondary canvas is always responsive. Restore even a letterboxed
// primary canvas without modifying its viewport or active render target.
void moi_canvas_enter(SDL_Window *other, SDL_Renderer *ren) {
    saved.window = window;
    saved.renderer = renderer;
    saved.responsive = responsive;
    saved.scale = scale;
    saved.width = width;
    saved.height = height;
    window = other;
    renderer = ren;
    responsive = true;
    moi_geometry_init(renderer);
    moi_canvas_resize();
}

void moi_canvas_leave(void) {
    window = saved.window;
    renderer = saved.renderer;
    responsive = saved.responsive;
    scale = saved.scale;
    width = saved.width;
    height = saved.height;
    saved.window = NULL;
    moi_geometry_init(renderer);
}

void moi_canvas_init(SDL_Window *win, SDL_Renderer *ren) {
    window = win;
    renderer = ren;
    moi_geometry_init(ren);
    responsive = false;
    width = 360;
    height = 640;
    scale = 1;
    SDL_Log("moi: renderer %s", SDL_GetRendererName(ren));
}

void moi_canvas_resize(void) {
    if (!responsive) return;
    int w, h;
    if (!SDL_GetRenderOutputSize(renderer, &w, &h) || w <= 0 || h <= 0) return;
    float dpi = SDL_GetWindowDisplayScale(window);
#ifdef __ANDROID__
    // A density configuration change can leave SDL's startup scale cached.
    if (moi_ui_density_dpi() > 0) dpi = moi_ui_density_dpi() / 160.0f;
#endif
    scale = dpi > 0 ? dpi : 1;
    width = w / scale;
    height = h / scale;
    SDL_SetRenderScale(renderer, scale, scale);
}

bool moi_canvas_rebind(SDL_Renderer *ren) {
    renderer = ren;
    moi_geometry_init(ren);
    if (!responsive)
        return SDL_SetRenderLogicalPresentation(ren, 360, 640, SDL_LOGICAL_PRESENTATION_LETTERBOX);
    moi_canvas_resize();
    return true;
}

static int moi_responsive(void) {
    if (responsive) return 1;
    if (!SDL_SetRenderLogicalPresentation(renderer, 0, 0, SDL_LOGICAL_PRESENTATION_DISABLED))
        return 0;
    responsive = true;
#ifndef __ANDROID__
    SDL_SetWindowResizable(window, true);
#ifndef MOI_MACOS // Cocoa window sizes are points, even on Retina displays.
    float dpi = SDL_GetWindowDisplayScale(window);
    if (dpi > 1) SDL_SetWindowSize(window, (int)(360 * dpi), (int)(640 * dpi));
#endif
#endif
    moi_canvas_resize();
    return 1;
}

static int moi_window_size(int width, int height) {
#ifndef __ANDROID__
    if (!responsive || saved.window) return 0;
    SDL_Rect room;
#ifdef MOI_MACOS
    int w = width, h = height;
#else
    int w = (int)SDL_roundf(width * scale), h = (int)SDL_roundf(height * scale);
#endif
    if (SDL_GetDisplayUsableBounds(SDL_GetDisplayForWindow(window), &room)) {
        w = SDL_min(w, SDL_max(1, room.w - 48));
        h = SDL_min(h, SDL_max(1, room.h - 80));
    }
    if (!SDL_SetWindowSize(window, w, h)) return 0;
    SDL_SetWindowPosition(window, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED);
    // SDL GPU recreates its swapchain on presentation. Finish the resize
    // before allocating render targets or reading pixels at the new size.
    if (SDL_strcmp(SDL_GetRendererName(renderer), SDL_GPU_RENDERER) == 0) {
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);
        SDL_RenderClear(renderer);
        SDL_RenderPresent(renderer);
    }
#ifdef MOI_LINUX
    if (!moi_resize_capture()) return 0;
#endif
    moi_canvas_resize();
    return 1;
#else
    (void)width; (void)height;
    return 0;
#endif
}

bool moi_canvas_contains(float x, float y) {
    return x >= 0 && x < width && y >= 0 && y < height;
}

// Window insets arrive in window coordinates. Use the same conversion as
// input, including the letterbox on the compatibility canvas.
static void moi_viewport(float *out) {
    out[0] = width;
    out[1] = height;
    out[2] = scale;
    float x0 = 0, y0 = 0, x1 = width, y1 = height;
    SDL_Rect safe;
    if (SDL_GetWindowSafeArea(window, &safe)) {
        SDL_RenderCoordinatesFromWindow(renderer, (float)safe.x, (float)safe.y, &x0, &y0);
        SDL_RenderCoordinatesFromWindow(renderer, (float)(safe.x + safe.w),
                                        (float)(safe.y + safe.h), &x1, &y1);
    }
    int bottom = saved.window ? 0 : moi_ui_visible_bottom();
    float unused, edge;
    if (bottom > 0 && SDL_RenderCoordinatesFromWindow(renderer, 0, (float)bottom, &unused, &edge))
        y1 = SDL_min(y1, edge);
    out[3] = SDL_clamp(x0, 0, width);
    out[4] = SDL_clamp(y0, 0, height);
    out[5] = SDL_max(0, SDL_min(width, x1) - out[3]);
    out[6] = SDL_max(0, SDL_min(height, y1) - out[4]);
}

// Insets share the pointer transform. Compatibility canvases can have
// letterboxing, so transform both edges instead of dividing by density.
static int moi_insets(int kind, float *out) {
    SDL_memset(out, 0, 4 * sizeof(*out));
    if (saved.window || kind < 0 || kind > 3) return 0;
    const int *snapshot = moi_ui_insets();
    const int *p = snapshot + 1 + kind * 4;
    int w, h;
    float x0, y0, x1, y1;
    if (!SDL_GetWindowSize(window, &w, &h) ||
        !SDL_RenderCoordinatesFromWindow(renderer, (float)p[0], (float)p[1], &x0, &y0) ||
        !SDL_RenderCoordinatesFromWindow(renderer, (float)(w-p[2]), (float)(h-p[3]), &x1, &y1))
        return 0;
    if (p[0]) out[0] = SDL_clamp(x0, 0, width);
    if (p[1]) out[1] = SDL_clamp(y0, 0, height);
    if (p[2]) out[2] = SDL_clamp(width - x1, 0, width);
    if (p[3]) out[3] = SDL_clamp(height - y1, 0, height);
    return (snapshot[0] >> kind) & 1;
}

static const char *moi_backend(void) { return SDL_GetRendererName(renderer); }
static int moi_texture_limit(void) {
    return (int)SDL_GetNumberProperty(SDL_GetRendererProperties(renderer),
                                    SDL_PROP_RENDERER_MAX_TEXTURE_SIZE_NUMBER, 0);
}

void moi_canvas_register(void) {
    moi_geometry_register();
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_insets);
    BIND(moi_responsive); BIND(moi_window_size); BIND(moi_viewport); BIND(moi_backend); BIND(moi_texture_limit);
#undef BIND
}
