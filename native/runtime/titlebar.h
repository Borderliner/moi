#pragma once
#include <SDL3/SDL.h>

// Stored in logical units alongside each host window. SDL calls hit tests
// synchronously from native event handlers, including during window changes.
typedef struct {
    int height, left, right;
} MoiTitlebar;

static inline SDL_HitTestResult moi_frame_hit(const MoiTitlebar *bar, SDL_WindowFlags flags,
        int w, int h, int x, int y, float scale, bool native_edges) {
    if (!bar->height || (flags & SDL_WINDOW_FULLSCREEN) ||
        x < 0 || y < 0 || x >= w || y >= h) return SDL_HITTEST_NORMAL;
    if (!native_edges && (flags & SDL_WINDOW_RESIZABLE) && !(flags & SDL_WINDOW_MAXIMIZED)) {
        const int edge = SDL_max(1, (int)SDL_roundf(5 * scale));
        const int corner = 2 * edge;
        bool left = x < edge, right = x >= w - edge, top = y < edge, bottom = y >= h - edge;
        if ((left || right || top || bottom) && (x < corner || x >= w - corner)) {
            if (y < corner) return x < corner ? SDL_HITTEST_RESIZE_TOPLEFT : SDL_HITTEST_RESIZE_TOPRIGHT;
            if (y >= h - corner) return x < corner ? SDL_HITTEST_RESIZE_BOTTOMLEFT : SDL_HITTEST_RESIZE_BOTTOMRIGHT;
        }
        if (left) return SDL_HITTEST_RESIZE_LEFT;
        if (right) return SDL_HITTEST_RESIZE_RIGHT;
        if (top) return SDL_HITTEST_RESIZE_TOP;
        if (bottom) return SDL_HITTEST_RESIZE_BOTTOM;
    }
    return y < bar->height * scale && x >= bar->left * scale && x < w - bar->right * scale
        ? SDL_HITTEST_DRAGGABLE : SDL_HITTEST_NORMAL;
}

#ifdef MOI_MACOS
bool moi_cocoa_titlebar(SDL_Window *window, bool enabled);
#endif
