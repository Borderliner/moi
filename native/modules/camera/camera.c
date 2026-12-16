#include <scheme.h>
#include "modules/camera/camera.h"
#include "rendering/geometry.h"

// One active stream on the SDL thread. Never retain a camera-owned frame.
// The last upright RGBA image backs both the preview and an explicit save.
static SDL_Renderer *renderer;
static Uint32 active_id;
static int state;
static SDL_Surface *frame;
static SDL_Texture *texture;
static bool dirty;
static SDL_IOStream *encoded;

void moi_camera_rebind(SDL_Renderer *next) {
    SDL_DestroyTexture(texture);
    texture = NULL;
    renderer = next;
    dirty = true;
}

static void clear_png(void) {
    if (encoded) SDL_CloseIO(encoded);
    encoded = NULL;
}

void moi_camera_close(void) {
    moi_capture_close();
    active_id = 0;
    SDL_DestroySurface(frame);
    frame = NULL;
    moi_camera_rebind(renderer);
    clear_png();
    state = CLOSED;
}

void moi_camera_removed(SDL_CameraID id) {
    if ((active_id && active_id == id)
#ifdef MOI_SERVICE_PROBE
        || (!active_id && frame && id == SDL_MAX_UINT32)
#endif
    ) {
        moi_camera_close();
        state = DISCONNECTED;
    }
}

static int moi_camera_status(void) {
    if (active_id) {
        int result = moi_capture_status();
        if (result != PENDING && result != READY) moi_camera_close();
        state = result;
    }
    return state;
}

static int moi_camera_open(Uint32 id, int width, int height) {
    if (active_id) return BUSY;
    if (!id) return UNAVAILABLE;
    int result = moi_capture_start(id, width, height);
    if (result == READY || result == PENDING) active_id = id;
    else moi_camera_close();
    state = result;
    return result;
}

static int accept_frame(SDL_Surface *source) {
    float angle = SDL_GetFloatProperty(SDL_GetSurfaceProperties(source), SDL_PROP_SURFACE_ROTATION_FLOAT, 0);
    SDL_Surface *next = angle ? SDL_RotateSurface(source, angle) : source;
    if (angle) SDL_DestroySurface(source);
    if (!next) return 0;
    if (frame && (next->w != frame->w || next->h != frame->h)) moi_camera_rebind(renderer);
    SDL_DestroySurface(frame);
    frame = next;
    dirty = true;
    return 1;
}

static int moi_camera_update(void) {
    if (moi_camera_status() != READY) return 0;
    SDL_Surface *source = moi_capture_frame();
    return source && accept_frame(source);
}

static int moi_camera_width(void) { return frame ? frame->w : 0; }
static int moi_camera_height(void) { return frame ? frame->h : 0; }

static int moi_camera_preview(const MoiPaint *paint, const double *box) {
    if (!frame || !renderer) return 0;
    if (!texture) {
        texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STREAMING,
                                    frame->w, frame->h);
        if (!texture) return 0;
    }
    if (dirty && !SDL_UpdateTexture(texture, NULL, frame->pixels, frame->pitch)) return 0;
    dirty = false;
    return moi_blit(paint, texture, (float)box[0], (float)box[1], (float)box[2], (float)box[3], 0xffffff);
}

static int moi_camera_png(void *bytes, int capacity) {
    if (capacity < 0) {
        clear_png();
        if (!frame) return 0;
        encoded = SDL_IOFromDynamicMem();
        if (encoded && SDL_SavePNG_IO(frame, encoded, false)) {
            Sint64 n = SDL_TellIO(encoded);
            if (n > 0 && n <= SDL_MAX_SINT32 && SDL_SeekIO(encoded, 0, SDL_IO_SEEK_SET) == 0)
                return (int)n;
        }
        clear_png();
        return 0;
    }
    size_t n = encoded ? SDL_ReadIO(encoded, bytes, (size_t)capacity) : 0;
    clear_png();
    return (int)n;
}

#ifdef MOI_SERVICE_PROBE
// Test-only, with SDL's device-free dummy driver on Windows.
static void moi_camera_test_remove(void) {
    moi_camera_removed(SDL_MAX_UINT32);
}

static int moi_camera_test_frame(void) {
    SDL_Surface *s = SDL_CreateSurface(64, 48, SDL_PIXELFORMAT_RGBA32);
    if (!s) return 0;
    SDL_FillSurfaceRect(s, NULL, SDL_MapSurfaceRGB(s, 48, 180, 90));
    SDL_SetFloatProperty(SDL_GetSurfaceProperties(s), SDL_PROP_SURFACE_ROTATION_FLOAT, 90);
    return accept_frame(s);
}
#endif

void moi_camera_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_camera_count); BIND(moi_camera_id); BIND(moi_camera_name);
    BIND(moi_camera_position); BIND(moi_camera_status); BIND(moi_camera_open);
    BIND(moi_camera_close); BIND(moi_camera_update); BIND(moi_camera_preview);
    BIND(moi_camera_width); BIND(moi_camera_height); BIND(moi_camera_png);
#ifdef MOI_SERVICE_PROBE
    BIND(moi_camera_test_frame); BIND(moi_camera_test_remove);
#endif
#undef BIND
}
