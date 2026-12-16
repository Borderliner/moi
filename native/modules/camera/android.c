#include "modules/camera/camera.h"
#include "platform/platform.h"
#include <camera/NdkCameraManager.h>
#include <media/NdkImageReader.h>

// Android YUV_420_888 may be planar or interleaved, with padding on any
// plane. Preserve all three row and pixel strides until conversion.
static ACameraManager *manager;
static ACameraIdList *list;
static ACameraDevice *device;
static ACameraCaptureSession *session;
static ACaptureRequest *request;
static ACameraOutputTarget *target;
static ACaptureSessionOutput *output;
static ACaptureSessionOutputContainer *outputs;
static AImageReader *reader;
static char *selected;
static Uint8 *yuv;
static int width, height, rotation;

// A close invalidates the ticket before releasing resources. Late callbacks
// from Android can only change the status of their own open request.
static SDL_AtomicInt ticket;
static int generation;
static void SDLCALL permission(void *ctx, const char *name, bool granted) {
    (void)name;
    int id = (int)(uintptr_t)ctx;
    SDL_CompareAndSwapAtomicInt(&ticket, id, id + (granted ? 1 : 2));
    moi_finish_camera_prompt();
}
static void lost(void *ctx, ACameraDevice *camera) {
    (void)camera;
    int id = (int)(uintptr_t)ctx;
    SDL_CompareAndSwapAtomicInt(&ticket, id + 1, id + 3);
}
static void failed(void *ctx, ACameraDevice *camera, int error) {
    (void)error;
    lost(ctx, camera);
}
static void session_changed(void *ctx, ACameraCaptureSession *capture) {
    (void)ctx;
    (void)capture;
}

int moi_camera_count(void) {
    if (list) ACameraManager_deleteCameraIdList(list);
    list = NULL;
    if (!manager) manager = ACameraManager_create();
    if (!manager || ACameraManager_getCameraIdList(manager, &list) != ACAMERA_OK) return 0;
    return list->numCameras;
}

Uint32 moi_camera_id(int index) {
    if (!list || index < 0 || index >= list->numCameras) return 0;
    const char *s = list->cameraIds[index];
    Uint32 id = SDL_crc32(0, s, SDL_strlen(s));
    return id ? id : 1;
}

const char *moi_camera_name(Uint32 id) {
    for (int i = 0; list && i < list->numCameras; ++i)
        if (moi_camera_id(i) == id) return list->cameraIds[i];
    return "";
}

int moi_camera_position(Uint32 id) {
    ACameraMetadata *meta = NULL;
    ACameraMetadata_const_entry entry;
    int result = SDL_CAMERA_POSITION_UNKNOWN;
    if (manager && ACameraManager_getCameraCharacteristics(manager, moi_camera_name(id), &meta) == ACAMERA_OK) {
        if (ACameraMetadata_getConstEntry(meta, ACAMERA_LENS_FACING, &entry) == ACAMERA_OK && entry.count) {
            if (*entry.data.u8 == ACAMERA_LENS_FACING_FRONT) result = SDL_CAMERA_POSITION_FRONT_FACING;
            if (*entry.data.u8 == ACAMERA_LENS_FACING_BACK) result = SDL_CAMERA_POSITION_BACK_FACING;
        }
        ACameraMetadata_free(meta);
    }
    return result;
}

static bool choose_size(int w, int h) {
    ACameraMetadata *meta = NULL;
    ACameraMetadata_const_entry entry;
    if (ACameraManager_getCameraCharacteristics(manager, selected, &meta) != ACAMERA_OK) return false;
    rotation = 0;
    if (ACameraMetadata_getConstEntry(meta, ACAMERA_SENSOR_ORIENTATION, &entry) == ACAMERA_OK && entry.count)
        rotation = *entry.data.i32; // moi's Android window is portrait
    int best = SDL_MAX_SINT32;
    if (ACameraMetadata_getConstEntry(meta, ACAMERA_SCALER_AVAILABLE_STREAM_CONFIGURATIONS, &entry) == ACAMERA_OK) {
        for (Uint32 i = 0; i + 3 < entry.count; i += 4) {
            const int32_t *p = entry.data.i32 + i;
            if (p[0] != AIMAGE_FORMAT_YUV_420_888 || p[3] != ACAMERA_SCALER_AVAILABLE_STREAM_CONFIGURATIONS_OUTPUT)
                continue;
            if (p[1] <= 0 || p[2] <= 0 || p[1] > 4096 || p[2] > 4096 || ((p[1] | p[2]) & 1)) continue;
            int distance = SDL_abs(w - p[1]) + SDL_abs(h - p[2]);
            if (distance < best) {
                best = distance;
                width = p[1];
                height = p[2];
            }
        }
    }
    ACameraMetadata_free(meta);
    return best != SDL_MAX_SINT32;
}

static bool begin_capture(void) {
    ANativeWindow *window = NULL;
    ACameraDevice_StateCallbacks events = { (void *)(uintptr_t)generation, lost, failed };
    ACameraCaptureSession_stateCallbacks callbacks = { NULL, session_changed, session_changed, session_changed };
    yuv = SDL_malloc((size_t)width * height * 3 / 2);
    return yuv &&
        AImageReader_new(width, height, AIMAGE_FORMAT_YUV_420_888, 3, &reader) == AMEDIA_OK &&
        AImageReader_getWindow(reader, &window) == AMEDIA_OK &&
        ACameraManager_openCamera(manager, selected, &events, &device) == ACAMERA_OK &&
        ACaptureSessionOutputContainer_create(&outputs) == ACAMERA_OK &&
        ACaptureSessionOutput_create(window, &output) == ACAMERA_OK &&
        ACaptureSessionOutputContainer_add(outputs, output) == ACAMERA_OK &&
        ACameraOutputTarget_create(window, &target) == ACAMERA_OK &&
        ACameraDevice_createCaptureRequest(device, TEMPLATE_PREVIEW, &request) == ACAMERA_OK &&
        ACaptureRequest_addTarget(request, target) == ACAMERA_OK &&
        ACameraDevice_createCaptureSession(device, outputs, &callbacks, &session) == ACAMERA_OK &&
        ACameraCaptureSession_setRepeatingRequest(session, NULL, 1, &request, NULL) == ACAMERA_OK;
}

int moi_capture_start(Uint32 id, int w, int h) {
    if (!list && !moi_camera_count()) return UNAVAILABLE;
    const char *name = moi_camera_name(id);
    if (!*name) return UNAVAILABLE;
    selected = SDL_strdup(name);
    if (!selected || !choose_size(w, h)) return UNAVAILABLE;
    if (!moi_claim_camera_prompt()) return BUSY;
    generation = generation >= SDL_MAX_SINT32 - 7 ? 4 : generation + 4;
    SDL_SetAtomicInt(&ticket, generation);
    if (!SDL_RequestAndroidPermission("android.permission.CAMERA", permission,
                                      (void *)(uintptr_t)generation)) {
        moi_finish_camera_prompt();
        return UNAVAILABLE;
    }
    return PENDING;
}

int moi_capture_status(void) {
    switch (SDL_GetAtomicInt(&ticket) - generation) {
    case 0: return PENDING;
    case 1: return (device || begin_capture()) ? READY : UNAVAILABLE;
    case 2: return DENIED;
    default: return DISCONNECTED;
    }
}

static bool copy_plane(AImage *image, int plane, Uint8 *dst, int w, int h) {
    int32_t row, step;
    int size;
    Uint8 *src;
    if (AImage_getPlaneData(image, plane, &src, &size) != AMEDIA_OK ||
        AImage_getPlaneRowStride(image, plane, &row) != AMEDIA_OK ||
        AImage_getPlanePixelStride(image, plane, &step) != AMEDIA_OK ||
        !src || row < 1 || step < 1 || (Sint64)(h - 1) * row + (Sint64)(w - 1) * step >= size)
        return false;
    for (int y = 0; y < h; ++y) {
        const Uint8 *line = src + y * row;
        if (step == 1) SDL_memcpy(dst, line, w);
        else for (int x = 0; x < w; ++x) dst[x] = line[x * step];
        dst += w;
    }
    return true;
}

SDL_Surface *moi_capture_frame(void) {
    AImage *image = NULL;
    if (!reader || AImageReader_acquireLatestImage(reader, &image) != AMEDIA_OK) return NULL;
    int area = width * height;
    bool ok = copy_plane(image, 0, yuv, width, height) &&
              copy_plane(image, 1, yuv + area, width / 2, height / 2) &&
              copy_plane(image, 2, yuv + area + area / 4, width / 2, height / 2);
    AImage_delete(image);
    if (!ok) return NULL;
    SDL_Surface *surface = SDL_CreateSurface(width, height, SDL_PIXELFORMAT_RGBA32);
    if (surface && !SDL_ConvertPixels(width, height, SDL_PIXELFORMAT_IYUV, yuv, width,
                                      surface->format, surface->pixels, surface->pitch)) {
        SDL_DestroySurface(surface);
        return NULL;
    }
    if (surface) SDL_SetFloatProperty(SDL_GetSurfaceProperties(surface), SDL_PROP_SURFACE_ROTATION_FLOAT, (float)rotation);
    return surface;
}

void moi_capture_close(void) {
    SDL_SetAtomicInt(&ticket, 0);
    if (session) ACameraCaptureSession_close(session);
    if (device) ACameraDevice_close(device);
    if (request) ACaptureRequest_free(request);
    if (target) ACameraOutputTarget_free(target);
    if (outputs) ACaptureSessionOutputContainer_free(outputs);
    if (output) ACaptureSessionOutput_free(output);
    if (reader) AImageReader_delete(reader);
    if (list) ACameraManager_deleteCameraIdList(list);
    if (manager) ACameraManager_delete(manager);
    SDL_free(yuv);
    SDL_free(selected);
    session = NULL;
    device = NULL;
    request = NULL;
    target = NULL;
    outputs = NULL;
    output = NULL;
    reader = NULL;
    list = NULL;
    manager = NULL;
    yuv = NULL;
    selected = NULL;
}
