#include "runtime/windows.h"
#include "runtime/titlebar.h"
#include "runtime/integration.h"
#include "runtime/events.h"
#ifdef MOI_MACOS
#include "moi-title.h"
#endif
#include "rendering/canvas.h"
#include "rendering/media.h"
#include "rendering/effects.h"
#include <scheme.h>
#ifdef __ANDROID__
#include "bridge.h"
#endif

typedef struct Viewport {
    SDL_Window *window;
    SDL_Renderer *renderer;
    MoiMedia *media;
    bool first_frame;
    MoiTitlebar bar;
    struct Viewport *next;
} Viewport;

static SDL_Window *primary;
static MoiTitlebar primary_bar;
static Viewport *others, *drawing;
static bool watch, drops;
static char *drop_data;
static char message[MOI_ACTION_SIZE];
int moi_windows_pending(void) { return moi_events_next(message); }

SDL_Window *moi_primary_window(void) { return primary; }
static Uint32 moi_window_primary(void) { return SDL_GetWindowID(primary); }
static Viewport *find_view(SDL_Window *window) {
    for (Viewport *p = others; p; p = p->next)
        if (p->window == window) return p;
    return NULL;
}
static SDL_Window *lookup(Uint32 id) {
    SDL_Window *window = SDL_GetWindowFromID(id);
    return window && (window == primary || find_view(window)) ? window : NULL;
}
static float unit_scale(SDL_Window *window) {
    // SDL window units can already be points (Retina). Convert logical
    // sizes to window coordinates exactly once, including fractional DPI.
    float density = SDL_GetWindowPixelDensity(window);
    float scale = SDL_GetWindowDisplayScale(window);
    return density > 0 && scale > 0 ? scale / density : 1;
}
#ifndef __ANDROID__
static SDL_HitTestResult SDLCALL frame_hit(SDL_Window *window, const SDL_Point *point, void *data) {
    int w, h;
    if (!SDL_GetWindowSize(window, &w, &h)) return SDL_HITTEST_NORMAL;
#ifdef MOI_MACOS
    const bool native_edges = true;
#else
    const bool native_edges = false;
#endif
    return moi_frame_hit(data, SDL_GetWindowFlags(window), w, h,
                         point->x, point->y, unit_scale(window), native_edges);
}

static bool decorate(SDL_Window *window, bool custom) {
#ifdef MOI_MACOS
    return moi_cocoa_titlebar(window, custom);
#else
    return SDL_SetWindowBordered(window, !custom);
#endif
}
#endif

static int moi_window_titlebar(Uint32 id, int height, int left, int right) {
#ifdef __ANDROID__
    (void)id; (void)height; (void)left; (void)right;
    return 0;
#else
    SDL_Window *window = lookup(id);
    if (!window || drawing || (SDL_GetWindowFlags(window) & SDL_WINDOW_FULLSCREEN)) return 0;
    MoiTitlebar *bar = window == primary ? &primary_bar : &find_view(window)->bar;
    MoiTitlebar previous = *bar;
    if (!height) {
        if (!previous.height) return 1;
        if (!decorate(window, false)) return 0;
        *bar = (MoiTitlebar){0};
        SDL_SetWindowHitTest(window, NULL, NULL);
        return 1;
    }
    *bar = (MoiTitlebar){height, left, right};
    if (previous.height) return 1;
    // Keep the system frame if a backend cannot hand dragging to the OS.
    if (!SDL_SetWindowHitTest(window, frame_hit, bar)) {
        *bar = previous;
        return 0;
    }
    if (!decorate(window, true)) {
        *bar = previous;
        SDL_SetWindowHitTest(window, NULL, NULL);
        return 0;
    }
    return 1;
#endif
}

static bool resize(SDL_Window *window, int width, int height) {
    float scale = unit_scale(window);
    return SDL_SetWindowSize(window, SDL_max(1, (int)SDL_roundf(width * scale)),
                             SDL_max(1, (int)SDL_roundf(height * scale)));
}
static Uint32 moi_window_open(const char *title, int width, int height) {
#ifdef __ANDROID__
    return 0;
#else
    if (drawing) return 0;
    Viewport *p = SDL_calloc(1, sizeof(*p));
    if (!p) return 0;
    p->window = SDL_CreateWindow(title, width, height,
        SDL_WINDOW_RESIZABLE | SDL_WINDOW_HIGH_PIXEL_DENSITY | SDL_WINDOW_HIDDEN);
    if (p->window && resize(p->window, width, height)) {
        p->renderer = SDL_CreateRenderer(p->window, NULL);
        if (!p->renderer) p->renderer = SDL_CreateRenderer(p->window, SDL_SOFTWARE_RENDERER);
    }
    if (p->renderer) p->media = moi_media_create(p->renderer);
    if (!p->media) {
        SDL_DestroyRenderer(p->renderer);
        SDL_DestroyWindow(p->window);
        SDL_free(p);
        return 0;
    }
    // A second blocking vsync would throttle the primary loop.
    SDL_SetRenderVSync(p->renderer, 0);
    p->first_frame = true;
    p->next = others;
    others = p;
    return SDL_GetWindowID(p->window);
#endif
}
static int moi_window_close(Uint32 id) {
    Viewport **slot = &others;
    while (*slot && SDL_GetWindowID((*slot)->window) != id) slot = &(*slot)->next;
    Viewport *p = *slot;
    if (!p || drawing) return 0;
    *slot = p->next;
    if (p->media) moi_media_destroy(p->media);
    SDL_DestroyRenderer(p->renderer);
    SDL_DestroyWindow(p->window);
    SDL_free(p);
    return 1;
}

static int moi_window_begin(Uint32 id, int color) {
    if (drawing) return 0;
    Viewport *p = find_view(SDL_GetWindowFromID(id));
    if (!p) return 0;
    if (!SDL_SetRenderDrawColor(p->renderer, (color >> 16) & 255, (color >> 8) & 255, color & 255, 255)
        || !SDL_RenderClear(p->renderer)) return 0;
    drawing = p;
    moi_canvas_enter(p->window, p->renderer);
    moi_media_select(p->media);
    return 1;
}
static int moi_window_end(int commit) {
    if (!drawing) return 0;
    Viewport *p = drawing;
    bool ok = commit && SDL_RenderPresent(p->renderer);
    moi_effects_end_frame(ok);
    moi_media_select(NULL);
    moi_canvas_leave();
    drawing = NULL;
    if (ok && p->first_frame) {
        ok = SDL_ShowWindow(p->window);
        if (ok) p->first_frame = false;
    }
    return ok;
}
void moi_windows_shutdown(void) {
    if (drawing) moi_window_end(0);
    while (others) moi_window_close(SDL_GetWindowID(others->window));
    SDL_free(drop_data);
    drop_data = NULL;
    drops = false;
    if (primary_bar.height) {
        SDL_SetWindowHitTest(primary, NULL, NULL);
        primary_bar = (MoiTitlebar){0};
    }
    primary = NULL;
    watch = false;
}

static int moi_window_info(Uint32 id, double *out) {
    SDL_Window *win = lookup(id);
    if (!win) return 0;
    int x = 0, y = 0, w, h, pw, ph;
    SDL_GetWindowPosition(win, &x, &y);
    if (!SDL_GetWindowSize(win, &w, &h) || !SDL_GetWindowSizeInPixels(win, &pw, &ph)) return 0;
    SDL_WindowFlags flags = SDL_GetWindowFlags(win);
    out[0] = x; out[1] = y; out[2] = w; out[3] = h;
    out[4] = pw; out[5] = ph;
    out[6] = SDL_GetWindowDisplayScale(win);
    out[7] = SDL_GetDisplayForWindow(win);
    out[8] = (flags & SDL_WINDOW_MINIMIZED) ? 1 : (flags & SDL_WINDOW_FULLSCREEN) ? 3 :
             (flags & SDL_WINDOW_MAXIMIZED) ? 2 : 0;
    out[9] = !(flags & SDL_WINDOW_HIDDEN);
    out[10] = !!(flags & SDL_WINDOW_INPUT_FOCUS);
    out[11] = !!(flags & SDL_WINDOW_ALWAYS_ON_TOP);
    return 1;
}
static const char *moi_window_title(Uint32 id) {
    SDL_Window *win = lookup(id);
    return win ? SDL_GetWindowTitle(win) : NULL;
}
static int moi_window_command(Uint32 id, int op, int a, int b, const char *title) {
    SDL_Window *win = lookup(id);
    if (!win || drawing) return 0;
    if (op == 0) return SDL_SetWindowFullscreen(win, a != 0);
#ifdef __ANDROID__
    if (op == 10) {
        JNIEnv *env = moi_jni_begin(4);
        if (!env) return 0;
        jobject activity = SDL_GetAndroidActivity();
        jmethodID set = moi_jni_method(env, activity, "requestOrientation", "(I)V");
        if (set) (*env)->CallVoidMethod(env, activity, set, a);
        return moi_jni_end(env) && set;
    }
#else
    switch (op) {
    case 1: return SDL_SetWindowTitle(win, title);
    case 2: return resize(win, a, b);
    case 3: return SDL_SetWindowPosition(win, a, b);
    case 4: return SDL_MinimizeWindow(win);
    case 5: return SDL_MaximizeWindow(win);
    case 6: return SDL_RestoreWindow(win);
    case 7: return SDL_RaiseWindow(win);
    case 8: return SDL_SetWindowAlwaysOnTop(win, a != 0);
    case 11: {
        float scale = unit_scale(win);
        return SDL_SetWindowMinimumSize(win, (int)SDL_roundf(a * scale), (int)SDL_roundf(b * scale));
    }
    case 9: {
        Viewport *view = find_view(win);
        if (view) view->first_frame = false;
        return a ? SDL_ShowWindow(win) : SDL_HideWindow(win);
    }
    }
#endif
    return 0;
}

static Uint32 moi_display_primary(void) { return SDL_GetPrimaryDisplay(); }
static int moi_displays(Uint32 *out, int capacity) {
    int count = 0;
    SDL_DisplayID *ids = SDL_GetDisplays(&count);
    if (!ids) return 0;
    if (count <= capacity) SDL_memcpy(out, ids, count * sizeof(*ids));
    SDL_free(ids);
    return count;
}
static const char *moi_display_name(Uint32 id) { return SDL_GetDisplayName(id); }
static int moi_display_info(Uint32 id, double *out) {
    SDL_Rect bounds, room;
    if (!SDL_GetDisplayBounds(id, &bounds)) return 0;
    if (!SDL_GetDisplayUsableBounds(id, &room)) room = bounds;
    const SDL_DisplayMode *mode = SDL_GetCurrentDisplayMode(id);
    out[0] = bounds.x; out[1] = bounds.y; out[2] = bounds.w; out[3] = bounds.h;
    out[4] = room.x; out[5] = room.y; out[6] = room.w; out[7] = room.h;
    out[8] = SDL_GetDisplayContentScale(id);
    out[9] = SDL_GetCurrentDisplayOrientation(id);
    out[10] = mode ? mode->refresh_rate : 0;
    return 1;
}

static int moi_watch_drops(int enabled) {
#ifdef __ANDROID__
    (void)enabled;
    return 0;
#else
    drops = enabled != 0;
    SDL_SetEventEnabled(SDL_EVENT_DROP_FILE, drops);
    SDL_SetEventEnabled(SDL_EVENT_DROP_TEXT, drops);
    SDL_SetEventEnabled(SDL_EVENT_DROP_BEGIN, drops);
    SDL_SetEventEnabled(SDL_EVENT_DROP_COMPLETE, drops);
    return 1;
#endif
}
static const char *moi_drop_data(void) { return drop_data ? drop_data : ""; }
static void moi_window_watch(int enabled) { watch = enabled != 0; }
static const char *moi_window_event(void) { return message; }
static int emit(const char *topic, Uint32 id, const char *kind, int a, int b) {
    // Only fixed atoms and integers cross the reader boundary.
    SDL_snprintf(message, sizeof(message), "(%s %u %s %d %d)", topic, id, kind, a, b);
    return 8;
}

int moi_windows_event(const SDL_Event *e) {
    if (e->type >= SDL_EVENT_DROP_FILE && e->type <= SDL_EVENT_DROP_COMPLETE) {
#if defined(MOI_MACOS) && defined(MOI_FILE_APP)
        // SDL's Cocoa delegate sends Finder Open events without a drop target.
        if (!e->drop.windowID) {
            if (e->type == SDL_EVENT_DROP_FILE) moi_queue_document(e->drop.data);
            return 0;
        }
#endif
        if (!drops) return 0;
        const char *kind = e->type == SDL_EVENT_DROP_FILE ? "file" :
                           e->type == SDL_EVENT_DROP_TEXT ? "text" :
                           e->type == SDL_EVENT_DROP_BEGIN ? "begin" : "complete";
        SDL_free(drop_data);
        drop_data = e->drop.data ? SDL_strdup(e->drop.data) : NULL;
        SDL_snprintf(message, sizeof(message), "(drop %u %s)", e->drop.windowID, kind);
        return 9;
    }
    if (e->type >= SDL_EVENT_DISPLAY_FIRST && e->type <= SDL_EVENT_DISPLAY_LAST) {
        moi_canvas_resize();
        if (!watch) return 5;
        const char *kind;
        switch (e->type) {
        case SDL_EVENT_DISPLAY_ADDED: kind = "connected"; break;
        case SDL_EVENT_DISPLAY_REMOVED: kind = "disconnected"; break;
        case SDL_EVENT_DISPLAY_MOVED: kind = "moved"; break;
        case SDL_EVENT_DISPLAY_ORIENTATION: kind = "orientation"; break;
        case SDL_EVENT_DISPLAY_CONTENT_SCALE_CHANGED: kind = "scale"; break;
        case SDL_EVENT_DISPLAY_USABLE_BOUNDS_CHANGED: kind = "usable-bounds"; break;
        default: kind = "mode"; break;
        }
        return emit("display", e->display.displayID, kind, e->display.data1, e->display.data2);
    }
#ifdef MOI_MACOS
    // SDL can restore its original style mask when leaving a Space.
    if (e->type == SDL_EVENT_WINDOW_LEAVE_FULLSCREEN) {
        SDL_Window *win = SDL_GetWindowFromEvent(e);
        Viewport *view = find_view(win);
        if (win && (win == primary ? primary_bar.height : (view && view->bar.height)))
            moi_cocoa_titlebar(win, true);
    }
#endif
    if (!others && !watch) return -1;
    SDL_Window *window = SDL_GetWindowFromEvent(e);
    Viewport *p = window && window != primary ? find_view(window) : NULL;
    if (e->type >= SDL_EVENT_WINDOW_FIRST && e->type <= SDL_EVENT_WINDOW_LAST) {
        Uint32 id = e->window.windowID;
        if (!p && id != moi_window_primary()) return 0;
        if (e->type == SDL_EVENT_WINDOW_CLOSE_REQUESTED) {
            if (!p) return 1;
            moi_window_close(id);
            return emit("window", id, "closed", 0, 0);
        }
        if (!p && !watch) return -1;
        const char *kind;
        switch (e->type) {
        case SDL_EVENT_WINDOW_EXPOSED: kind = "exposed"; break;
        case SDL_EVENT_WINDOW_RESIZED: kind = "resized"; break;
        case SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED: kind = "pixels"; break;
        case SDL_EVENT_WINDOW_SAFE_AREA_CHANGED: kind = "insets"; break;
        case SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED: kind = "scale"; break;
        case SDL_EVENT_WINDOW_DISPLAY_CHANGED: kind = "display"; break;
        case SDL_EVENT_WINDOW_MOVED: kind = "moved"; break;
        case SDL_EVENT_WINDOW_MINIMIZED: kind = "minimized"; break;
        case SDL_EVENT_WINDOW_MAXIMIZED: kind = "maximized"; break;
        case SDL_EVENT_WINDOW_RESTORED: kind = "restored"; break;
        case SDL_EVENT_WINDOW_ENTER_FULLSCREEN: kind = "fullscreen"; break;
        case SDL_EVENT_WINDOW_LEAVE_FULLSCREEN: kind = "windowed"; break;
        case SDL_EVENT_WINDOW_SHOWN: kind = "shown"; break;
        case SDL_EVENT_WINDOW_HIDDEN: kind = "hidden"; break;
        default: return p ? 0 : -1;
        }
        if (!p) moi_canvas_resize();
        return emit("window", id, kind, e->window.data1, e->window.data2);
    }
    if (!p) return -1;
    Uint32 id = SDL_GetWindowID(window);
    switch (e->type) {
    case SDL_EVENT_MOUSE_BUTTON_DOWN:
    case SDL_EVENT_MOUSE_BUTTON_UP: {
        float x, y;
        if (!SDL_RenderCoordinatesFromWindow(p->renderer, e->button.x, e->button.y, &x, &y)) return 0;
        return emit("window", id, e->type == SDL_EVENT_MOUSE_BUTTON_DOWN ? "press" : "release",
                    (int)SDL_roundf(x), (int)SDL_roundf(y));
    }
    case SDL_EVENT_MOUSE_MOTION: {
        float x, y;
        if (!SDL_RenderCoordinatesFromWindow(p->renderer, e->motion.x, e->motion.y, &x, &y)) return 0;
        return emit("window", id, "motion", (int)SDL_roundf(x), (int)SDL_roundf(y));
    }
    case SDL_EVENT_MOUSE_WHEEL:
        return emit("window", id, "wheel", (int)SDL_roundf(e->wheel.x * 1000), (int)SDL_roundf(e->wheel.y * 1000));
    case SDL_EVENT_KEY_DOWN:
    case SDL_EVENT_KEY_UP:
        return emit("window", id, e->type == SDL_EVENT_KEY_DOWN ? "key-down" : "key-up",
                    (int)e->key.key, (int)e->key.mod);
    case SDL_EVENT_RENDER_DEVICE_LOST:
        moi_window_close(id);
        return emit("window", id, "closed", 0, 0);
    case SDL_EVENT_RENDER_DEVICE_RESET:
    case SDL_EVENT_RENDER_TARGETS_RESET:
        if (p->media) moi_media_destroy(p->media);
        p->media = moi_media_create(p->renderer);
        if (!p->media) {
            moi_window_close(id);
            return emit("window", id, "closed", 0, 0);
        }
        return emit("window", id, "exposed", 0, 0);
    default: return 0;
    }
}

void moi_windows_register(SDL_Window *main) {
    primary = main;
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_window_primary); BIND(moi_window_open); BIND(moi_window_close);
    BIND(moi_window_begin); BIND(moi_window_end); BIND(moi_window_info);
    BIND(moi_window_titlebar);
    BIND(moi_window_title); BIND(moi_window_command); BIND(moi_window_watch);
    BIND(moi_watch_drops); BIND(moi_drop_data);
    BIND(moi_window_event); BIND(moi_displays); BIND(moi_display_primary);
    BIND(moi_display_name); BIND(moi_display_info);
#undef BIND
}
