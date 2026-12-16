#include "modules/camera/camera.h"
#include "platform/platform.h"

static SDL_Camera *camera;
static SDL_CameraID *devices;
static int count;

int moi_camera_count(void) {
    SDL_free(devices);
    devices = NULL;
    count = 0;
    if (!SDL_WasInit(SDL_INIT_CAMERA) && !SDL_InitSubSystem(SDL_INIT_CAMERA)) return 0;
    devices = SDL_GetCameras(&count);
    return devices ? count : 0;
}

Uint32 moi_camera_id(int index) {
    return devices && index >= 0 && index < count ? devices[index] : 0;
}

const char *moi_camera_name(Uint32 id) {
    const char *name = SDL_GetCameraName(id);
    return name ? name : "";
}

int moi_camera_position(Uint32 id) { return SDL_GetCameraPosition(id); }

int moi_capture_status(void) {
    if (!camera) return CLOSED;
    switch (SDL_GetCameraPermissionState(camera)) {
    case SDL_CAMERA_PERMISSION_STATE_DENIED: return DENIED;
    case SDL_CAMERA_PERMISSION_STATE_APPROVED: return READY;
    default: return PENDING;
    }
}

int moi_capture_start(Uint32 id, int width, int height) {
#ifdef __APPLE__
    int status = moi_camera_permission_status();
    if (status == MOI_BUSY) return BUSY;
    if (status == MOI_DENIED) return DENIED;
    if (status == MOI_UNAVAILABLE) return UNAVAILABLE;
#endif
    SDL_CameraSpec spec = {0};
    spec.width = width;
    spec.height = height;
    spec.format = SDL_PIXELFORMAT_RGBA32;
    spec.colorspace = SDL_COLORSPACE_SRGB;
    spec.framerate_numerator = 30;
    spec.framerate_denominator = 1;
    camera = SDL_OpenCamera(id, &spec);
    return camera ? moi_capture_status() : UNAVAILABLE;
}

SDL_Surface *moi_capture_frame(void) {
    SDL_Surface *source = SDL_AcquireCameraFrame(camera, NULL);
    if (!source) return NULL;
    SDL_Surface *copy = SDL_DuplicateSurface(source);
    if (copy) {
        float angle = SDL_GetFloatProperty(SDL_GetSurfaceProperties(source), SDL_PROP_SURFACE_ROTATION_FLOAT, 0);
        SDL_SetFloatProperty(SDL_GetSurfaceProperties(copy), SDL_PROP_SURFACE_ROTATION_FLOAT, angle);
    }
    SDL_ReleaseCameraFrame(camera, source);
    return copy;
}

void moi_capture_close(void) {
    if (camera) SDL_CloseCamera(camera);
    camera = NULL;
    SDL_free(devices);
    devices = NULL;
    count = 0;
}
