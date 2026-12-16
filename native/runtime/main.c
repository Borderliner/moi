#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>
#ifdef MOI_LINUX
#include <SDL3/SDL_opengl.h>
#endif
#include <scheme.h>
#include <stdlib.h>
#include <string.h>
#include "platform/platform.h"
#include "runtime/modules.h"
#include "runtime/windows.h"
#include "runtime/integration.h"
#include "runtime/documents.h"
#include "rendering/canvas.h"
#include "modules/camera/camera.h"
#include "input/peripherals.h"
#include "rendering/media.h"
#ifdef MOI_PLUGINS
#include "plugins/plugin_manager.h"
#endif
#include "rendering/effects.h"
#include "input/ui.h"
#include "accessibility/access.h"
#ifndef __ANDROID__
#include "moi-title.h"
#else
#include <sys/system_properties.h>
#define MOI_TITLE "moi"
#endif

// The Activity runs on a different thread from Chez. Keep a small FIFO
// through surface creation and pause, and deliver links on the SDL thread.
#define LINK_CAPACITY 8
#define LINK_LENGTH 2048
static SDL_SpinLock link_lock;
static char links[LINK_CAPACITY][LINK_LENGTH + 1], current_link[LINK_LENGTH + 1];
static int link_head, link_count;
#ifdef __ANDROID__
static SDL_Semaphore *input_ready;
static SDL_AtomicInt waiting;
#endif
static void queue_link(const char *uri) {
    if (!uri || !*uri || strlen(uri) > LINK_LENGTH) return;
    for (const unsigned char *p = (const unsigned char *)uri; *p; ++p)
        if (*p < 33 || *p > 126) return;
    SDL_LockSpinlock(&link_lock);
    if (link_count < LINK_CAPACITY) {
        SDL_strlcpy(links[(link_head + link_count) % LINK_CAPACITY], uri, LINK_LENGTH + 1);
        ++link_count;
#ifdef __ANDROID__
        // A new intent can arrive without a corresponding SDL event.
        if (SDL_CompareAndSwapAtomicInt(&waiting, 1, 0)) SDL_SignalSemaphore(input_ready);
#endif
    }
    SDL_UnlockSpinlock(&link_lock);
}
static bool pop_link(void) {
    SDL_LockSpinlock(&link_lock);
    bool ready = link_count != 0;
    if (ready) {
        SDL_strlcpy(current_link, links[link_head], LINK_LENGTH + 1);
        link_head = (link_head + 1) % LINK_CAPACITY;
        --link_count;
    }
    SDL_UnlockSpinlock(&link_lock);
    return ready;
}
static const char *moi_link(void) { return current_link; }
#ifdef __ANDROID__
#include <jni.h>
JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_queueLink(
        JNIEnv *env, jclass cls, jstring value) {
    (void)cls;
    if (!value || (*env)->GetStringLength(env, value) > LINK_LENGTH) return;
    const char *uri = (*env)->GetStringUTFChars(env, value, NULL);
    if (uri) {
        queue_link(uri);
        (*env)->ReleaseStringUTFChars(env, value, uri);
    }
}
#endif

static SDL_Window *window;
static SDL_Renderer *renderer;
static SDL_AtomicInt suspended;
static SDL_AtomicInt stopping;
static SDL_AtomicInt transitions;
static int handled;
static int x, y;
static bool smoke;
static bool presented;
static int frames;
static bool simulate_loss;
#ifdef MOI_RENDER_BENCHMARK
#include "../../tests/renderer-profile.h"
#endif
#ifdef MOI_DEVELOPMENT
#include "runtime/trace.h"
#endif

// Keep the usual SDL_Renderer draw queue on top of SDL_GPU. SDL owns the
// device and swapchain, so textures and shaders share the renderer lifetime.
static SDL_Renderer *create_renderer(const char *choice) {
    SDL_Renderer *ren = NULL;
#ifdef __ANDROID__
    // SDL 3.4.22 dereferences a null Vulkan entry point on the API 30
    // emulator before it can return a failure. Keep physical devices on GPU.
    char emulator[PROP_VALUE_MAX];
    if (!SDL_strcmp(choice, "gpu") && SDL_GetAndroidSDKVersion() == 30 &&
        __system_property_get("ro.kernel.qemu", emulator) > 0 && !SDL_strcmp(emulator, "1")) {
        SDL_Log("moi: using default renderer on Android 11 emulator");
        choice = "default";
    }
#endif
    if (SDL_strcmp(choice, "gpu") == 0) {
#ifdef _WIN32
        // Establish the physical size before creating the swapchain. GPU
        // backbuffers only resize at presentation, after the first readback.
        float dpi = SDL_GetWindowDisplayScale(window);
        if (dpi > 1) SDL_SetWindowSize(window, (int)(360 * dpi), (int)(640 * dpi));
#endif
        SDL_PropertiesID props = SDL_CreateProperties();
        if (props &&
            SDL_SetPointerProperty(props, SDL_PROP_RENDERER_CREATE_WINDOW_POINTER, window) &&
            SDL_SetStringProperty(props, SDL_PROP_RENDERER_CREATE_NAME_STRING, SDL_GPU_RENDERER) &&
#ifdef MOI_MACOS
            // The standard SDL output uses UNORM targets. MacFamily1 cannot
            // write *_UNORM_SRGB targets used by linear-light rendering.
            SDL_SetNumberProperty(props, SDL_PROP_RENDERER_CREATE_OUTPUT_COLORSPACE_NUMBER, SDL_COLORSPACE_SRGB) &&
            SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_METAL_ALLOW_MACFAMILY1_BOOLEAN, true) &&
            SDL_SetBooleanProperty(props, SDL_PROP_RENDERER_CREATE_GPU_SHADERS_MSL_BOOLEAN, true) &&
#endif
            SDL_SetBooleanProperty(props, SDL_PROP_RENDERER_CREATE_GPU_SHADERS_SPIRV_BOOLEAN, true) &&
            SDL_SetBooleanProperty(props, SDL_PROP_RENDERER_CREATE_GPU_SHADERS_DXIL_BOOLEAN, true))
            ren = SDL_CreateRendererWithProperties(props);
        SDL_DestroyProperties(props);
        if (ren) {
            SDL_GPUDevice *device = SDL_GetGPURendererDevice(ren);
            SDL_Log("moi: GPU driver %s", SDL_GetGPUDeviceDriver(device));
            return ren;
        }
        SDL_Log("moi: GPU unavailable, falling back: %s", SDL_GetError());
    }
    if (SDL_strcmp(choice, "software") != 0) ren = SDL_CreateRenderer(window, NULL);
    if (!ren) ren = SDL_CreateRenderer(window, SDL_SOFTWARE_RENDERER);
    return ren;
}

#ifdef MOI_LINUX
// A Vulkan or OpenGL renderer can still be software, particularly on WSLg.
// Query the device used by this frame instead of enumerating host adapters.
static void log_linux_display(void) {
    const char *name = SDL_GetRendererName(renderer);
    const char *adapter = NULL;
    SDL_Log("moi: video driver %s", SDL_GetCurrentVideoDriver());
    if (!SDL_strcmp(name, SDL_GPU_RENDERER)) {
        SDL_GPUDevice *device = SDL_GetGPURendererDevice(renderer);
        if (device) adapter = SDL_GetStringProperty(SDL_GetGPUDeviceProperties(device),
                                                   SDL_PROP_GPU_DEVICE_NAME_STRING, NULL);
    } else if (SDL_strncmp(name, "opengl", 6) == 0 && SDL_GL_GetCurrentContext()) {
        typedef const GLubyte *(*GetString)(GLenum);
        GetString get_string = (GetString)SDL_GL_GetProcAddress("glGetString");
        if (get_string) adapter = (const char *)get_string(GL_RENDERER);
    }
    if (adapter && *adapter) SDL_Log("moi: graphics device %s", adapter);
}

// A hidden Wayland surface can keep its original buffer after a resize.
// Read back a texture at the requested size without mapping the test window.
static SDL_Texture *capture;
bool moi_resize_capture(void) {
    if (!smoke) return true;
    if (capture) {
        SDL_SetRenderTarget(renderer, NULL);
        SDL_DestroyTexture(capture);
        capture = NULL;
    }
    int w, h;
    SDL_SyncWindow(window);
    if (!SDL_GetWindowSizeInPixels(window, &w, &h)) return false;
    capture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA8888, SDL_TEXTUREACCESS_TARGET, w, h);
    return capture && SDL_SetRenderTarget(renderer, capture);
}
#endif

static int renderer_lost(void) {
#ifdef MOI_LINUX
    capture = NULL; // Destroyed with the renderer.
#endif
#ifdef MOI_CAMERA
    moi_camera_rebind(NULL);
#endif
    moi_media_clear();
    SDL_DestroyRenderer(renderer);
    renderer = create_renderer("software");
    if (!renderer || !moi_canvas_rebind(renderer)) {
        SDL_LogError(SDL_LOG_CATEGORY_RENDER, "moi: renderer recovery failed: %s", SDL_GetError());
        return 1;
    }
    moi_media_init(renderer);
#ifdef MOI_CAMERA
    moi_camera_rebind(renderer);
#endif
    moi_ui_rebind(renderer);
    SDL_Log("moi: recovered on %s", SDL_GetRendererName(renderer));
    return 5;
}

static void moi_log(const char *message) { SDL_Log("moi: %s", message); }
static void moi_color(int rgb) {
    SDL_SetRenderDrawColor(moi_canvas_renderer(), (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 255);
}
static void moi_clear(int rgb) {
    moi_color(rgb);
    SDL_RenderClear(moi_canvas_renderer());
}
static void moi_rect(int left, int top, int width, int height, int rgb) {
    SDL_FRect r = {(float)left, (float)top, (float)width, (float)height};
    moi_color(rgb);
    SDL_RenderFillRect(moi_canvas_renderer(), &r);
}
static void moi_text(int left, int top, int scale, int rgb, const char *s) {
    moi_color(rgb);
    float sx, sy;
    SDL_GetRenderScale(moi_canvas_renderer(), &sx, &sy);
    SDL_SetRenderScale(moi_canvas_renderer(), sx * scale, sy * scale);
    SDL_RenderDebugText(moi_canvas_renderer(), (float)left / scale, (float)top / scale, s);
    SDL_SetRenderScale(moi_canvas_renderer(), sx, sy);
}
static int moi_x(void) { return x; }
static int moi_y(void) { return y; }
static double moi_seconds(void) { return SDL_GetTicks() / 1000.0; }
static void moi_delay(int ms) { SDL_Delay(ms); }

// Keep events queued for moi_next. Live commands and plugin redraw callbacks
// can arrive outside SDL, so keep their existing polling bound.
static void moi_wait(int ms) {
#ifdef MOI_LINUX
    if (moi_menu_pump() || moi_access_pump()) ms = SDL_min(ms, 40);
#endif
#if defined(MOI_DEVELOPMENT) || defined(MOI_PLUGINS)
    ms = SDL_min(ms, 12);
#elif defined(MOI_GAMEPAD)
    ms = SDL_min(ms, 100);
#endif
#ifdef __ANDROID__
    // Android delivers input on a separate thread. Sleep on a notification
    // instead of spinning in SDL's generic event-pump timeout loop.
    if (input_ready) {
        SDL_LockSpinlock(&link_lock);
        bool pending = link_count != 0;
        SDL_SetAtomicInt(&waiting, 1);
        SDL_UnlockSpinlock(&link_lock);
        if (!pending && !SDL_HasEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST) &&
            handled == SDL_GetAtomicInt(&transitions) && !SDL_GetAtomicInt(&stopping))
            SDL_WaitSemaphoreTimeout(input_ready, ms);
        SDL_SetAtomicInt(&waiting, 0);
        return;
    }
#endif
    SDL_WaitEventTimeout(NULL, ms);
}

static bool SDLCALL lifecycle(void *data, SDL_Event *e) {
    (void)data;
    // Mobile lifecycle events may only reach this watch, outside the poll
    // queue. Count each edge so a full pause/resume between polls survives.
    if (e->type == SDL_EVENT_WILL_ENTER_BACKGROUND &&
        SDL_CompareAndSwapAtomicInt(&suspended, 0, 1))
        SDL_AddAtomicInt(&transitions, 1);
    if (e->type == SDL_EVENT_DID_ENTER_FOREGROUND &&
        SDL_CompareAndSwapAtomicInt(&suspended, 1, 0))
        SDL_AddAtomicInt(&transitions, 1);
    if (e->type == SDL_EVENT_TERMINATING) SDL_SetAtomicInt(&stopping, 1);
#ifdef __ANDROID__
    if (SDL_CompareAndSwapAtomicInt(&waiting, 1, 0)) SDL_SignalSemaphore(input_ready);
#endif
    return true;
}

static int moi_active(void) { return !SDL_GetAtomicInt(&suspended); }

static void moi_present(void) {
    if (!moi_active()) {
        moi_effects_end_frame(false);
        return;
    }
#ifdef MOI_PLUGINS
    moi_plugins_draw(renderer);
#endif
#ifdef MOI_RENDER_BENCHMARK
    profile_capture();
#endif
    if (smoke) {
        char filename[48];
        SDL_snprintf(filename, sizeof(filename), "frame-%d.png", frames++);
        SDL_Surface *pixels = SDL_RenderReadPixels(renderer, NULL);
        if (!pixels || !SDL_SavePNG(pixels, filename)) SDL_Log("Capture failed: %s", SDL_GetError());
        SDL_DestroySurface(pixels);
    }
#ifdef MOI_LINUX
    if (capture) SDL_SetRenderTarget(renderer, NULL);
#endif
    bool ok = SDL_RenderPresent(renderer);
#ifdef MOI_LINUX
    if (capture) SDL_SetRenderTarget(renderer, capture);
#endif
    moi_effects_end_frame(ok);
#ifdef MOI_RENDER_BENCHMARK
    if (ok) profile_frame();
#endif
    if (ok && !presented) {
        presented = true;
#ifdef MOI_LINUX
        if (smoke) log_linux_display();
#endif
        moi_log("first frame");
#ifndef __ANDROID__
        // The responsive layout and GPU swapchain may both have resized
        // during startup. Only expose a fully presented application frame.
        if (!smoke && !SDL_ShowWindow(window))
            SDL_Log("moi: cannot show window: %s", SDL_GetError());
#endif
    }
}

// Return normalized events to Scheme. Convert touch coordinates through the
// same logical viewport as mouse clicks and ignore SDL's synthetic clicks.
static int moi_next(void) {
#ifdef MOI_LINUX
    moi_access_pump();
#endif
    if (SDL_GetAtomicInt(&stopping)) return 1;
    if (handled != SDL_GetAtomicInt(&transitions)) {
        ++handled;
#ifdef MOI_PLUGINS
        moi_plugins_active((handled & 1) == 0);
#endif
        if (handled & 1) {
#ifdef MOI_CAMERA
            moi_camera_close();
#endif
            moi_peripherals_close();
            moi_ui_suspend();
            return 3;
        }
        return 4;
    }
    if (moi_active() && pop_link()) return 7;
#ifdef MOI_LINUX
    moi_menu_pump();
#endif
    if (moi_active() && moi_next_action()) return 8;
    if (smoke) {
        if (simulate_loss && frames == 1) {
            simulate_loss = false;
            return renderer_lost();
        }
        if (frames >= 3) return 1;
        if (frames > 0) {
            x = 180;
            y = frames == 1 ? 300 : 560;
            return 2;
        }
    }
    SDL_Event e;
    while (SDL_PollEvent(&e)) {
        int route = moi_windows_event(&e);
        if (route > 0) return route;
        if (!route) continue;
#ifdef MOI_GAMEPAD
        if (e.type == SDL_EVENT_GAMEPAD_REMOVED) moi_pad_close(e.gdevice.which);
#endif
#ifdef MOI_CAMERA
        if (e.type == SDL_EVENT_CAMERA_DEVICE_REMOVED) moi_camera_removed(e.cdevice.which);
#endif
#ifdef MOI_PLUGINS
        if (moi_plugins_event(&e)) continue;
#endif
        int input = moi_ui_event(&e);
        if (input > 0) return input;
        if (!input) continue;
        switch (e.type) {
        case SDL_EVENT_QUIT: return 1;
        case SDL_EVENT_KEY_DOWN:
            if (e.key.key == SDLK_ESCAPE || e.key.key == SDLK_AC_BACK) return 1;
            break;
        case SDL_EVENT_MOUSE_BUTTON_DOWN:
            if (e.button.which == SDL_TOUCH_MOUSEID || e.button.button != SDL_BUTTON_LEFT) break;
            if (!SDL_ConvertEventToRenderCoordinates(renderer, &e)) break;
            if (!moi_canvas_contains(e.button.x, e.button.y)) break;
            x = (int)e.button.x;
            y = (int)e.button.y;
            return 2;
        case SDL_EVENT_FINGER_DOWN: {
            if (e.tfinger.touchID == SDL_MOUSE_TOUCHID) break;
            int w, h;
            float lx, ly;
            if (!SDL_GetWindowSize(window, &w, &h) ||
                !SDL_RenderCoordinatesFromWindow(renderer, e.tfinger.x * w, e.tfinger.y * h, &lx, &ly))
                break;
            if (!moi_canvas_contains(lx, ly)) break;
            x = (int)lx;
            y = (int)ly;
            return 2;
        }
        case SDL_EVENT_RENDER_DEVICE_LOST:
            return renderer_lost();
        case SDL_EVENT_RENDER_DEVICE_RESET:
        case SDL_EVENT_RENDER_TARGETS_RESET:
#ifdef MOI_CAMERA
            moi_camera_rebind(renderer);
#endif
            moi_media_clear();
            moi_canvas_resize();
            return 5;
        case SDL_EVENT_WINDOW_EXPOSED:
        case SDL_EVENT_WINDOW_SAFE_AREA_CHANGED:
        case SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED:
        case SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED:
            moi_canvas_resize();
            return 5;
        }
    }
#ifdef MOI_PLUGINS
    if (moi_plugins_redraw()) return 5;
#endif
    return 0;
}

// Copy into Scheme-owned memory and release SDL's UTF-8 allocation.
static int moi_preferences(const char *app, void *out, int capacity) {
    char *path = SDL_GetPrefPath("moi", app);
    if (!path) return -1;
    size_t n = SDL_strlen(path);
    if (capacity >= 0 && n <= (size_t)capacity) SDL_memcpy(out, path, n);
    SDL_free(path);
    return n > SDL_MAX_SINT32 ? -1 : (int)n;
}

// Rename only within the application directory. In particular, Windows
// requires replace-existing semantics for an atomic save over an old file.
static int moi_replace_file(const char *from, const char *to) {
    return SDL_RenamePath(from, to) ? 1 : 0;
}

static void register_api(void) {
    moi_windows_register(window);
    moi_menus_register();
    moi_documents_register();
    moi_modules_register(window);
#ifdef MOI_RENDER_BENCHMARK
    Sforeign_symbol("moi_profile", (void *)profile_mark);
#endif
#ifdef MOI_DEVELOPMENT
    Sforeign_symbol("moi_trace", (void *)moi_trace);
#endif
    moi_peripherals_register();
    moi_canvas_register();
    moi_media_register();
    moi_ui_register();
#ifdef MOI_PLUGINS
    moi_plugins_init(window);
#endif
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_preferences); BIND(moi_replace_file);
    BIND(moi_log); BIND(moi_clear); BIND(moi_rect); BIND(moi_text); BIND(moi_present);
    BIND(moi_link); BIND(moi_x); BIND(moi_y); BIND(moi_next); BIND(moi_seconds); BIND(moi_delay);
    BIND(moi_wait); BIND(moi_active); BIND(moi_haptic); BIND(moi_power); BIND(moi_sensor_open);
    BIND(moi_sensor_axis); BIND(moi_sensor_close);
    BIND(moi_gyro_open); BIND(moi_gyro_axis);
    BIND(moi_system_action);
    BIND(moi_request_permission); BIND(moi_permission_result);
    BIND(moi_camera_permission_status); BIND(moi_request_camera_permission);
    BIND(moi_system_preference); BIND(moi_preferred_locales); BIND(moi_open_url);
#undef BIND
}

static void fatal_chez(void) {
    SDL_LogCritical(SDL_LOG_CATEGORY_APPLICATION, "moi: Chez initialization or execution failed");
    abort();
}

static void *read_boot(const char *name, size_t *length) {
#ifdef __ANDROID__
    return SDL_LoadFile(name, length);
#else
    char *path = NULL;
    if (SDL_asprintf(&path, "%s%s", SDL_GetBasePath(), name) < 0) return NULL;
    void *bytes = SDL_LoadFile(path, length);
    SDL_free(path);
    return bytes;
#endif
}

static void *load_boot(const char *name, size_t *length) {
    void *bytes = read_boot(name, length);
    if (!bytes) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "moi: cannot read %s: %s", name, SDL_GetError());
    } else if (*length == 0) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION, "moi: empty boot asset: %s", name);
        SDL_free(bytes);
        return NULL;
    }
    return bytes;
}

static int run_chez(void) {
#ifdef MOI_PLUGINS
    if (!moi_plugins_prepare()) return 1;
#endif
    if (strcmp(VERSION, Skernel_version()) != 0) {
        SDL_Log("moi: Chez headers %s, kernel %s", VERSION, Skernel_version());
        return 1;
    }
    size_t base_len = 0, app_len = 0;
    void *base = load_boot("petite.boot", &base_len);
    if (!base) return 1;
    void *app = load_boot("app.boot", &app_len);
    if (!app) {
        SDL_free(base);
        return 1;
    }
    SDL_Log("moi: starting Chez %s (%s)", VERSION, MACHINE_TYPE);
    Sscheme_init(fatal_chez);
    Sregister_boot_file_bytes("petite.boot", base, (iptr)base_len);
    Sregister_boot_file_bytes("app.boot", app, (iptr)app_len);
    Sbuild_heap(NULL, register_api);
    SDL_free(base);
    SDL_free(app);
#ifdef MOI_DEVELOPMENT
    trace_heap = moi_trace(0);
#endif
    moi_log("heap ready");
    const char *args[] = {"moi", smoke ? "--smoke" : NULL, NULL};
    int status = Sscheme_start(smoke ? 2 : 1, args);
#ifdef MOI_PLUGINS
    moi_plugins_close();
#endif
    Sscheme_deinit();
    return status;
}

int main(int argc, char **argv) {
#ifdef MOI_DEVELOPMENT
    trace_begin();
#endif
#ifdef MOI_RENDER_BENCHMARK
    profile_begin();
#endif
    smoke = argc > 1 && !SDL_strcmp(argv[1], "--smoke");
    simulate_loss = smoke && argc > 2 && !SDL_strcmp(argv[2], "--device-lost");
    presented = false;
    frames = 0;
    SDL_SetAtomicInt(&suspended, 0);
    SDL_SetAtomicInt(&stopping, 0);
    SDL_SetAtomicInt(&transitions, 0);
    handled = 0;
#ifndef __ANDROID__
    if (argc == 3 && !SDL_strcmp(argv[1], "--open")) queue_link(argv[2]);
#endif
#ifdef _WIN32
    SDL_SetHint(SDL_HINT_WINDOWS_INTRESOURCE_ICON, "1");
    SDL_SetHint(SDL_HINT_WINDOWS_INTRESOURCE_ICON_SMALL, "1");
#elif defined(__ANDROID__)
    // Return from SDL_PollEvent on pause so the app thread can close
    // cameras and sensors immediately. The paused Scheme loop sleeps.
    SDL_SetHint(SDL_HINT_ANDROID_BLOCK_ON_PAUSE, "0");
#endif
    if (!SDL_Init(SDL_INIT_VIDEO)) {
        SDL_Log("SDL initialization failed: %s", SDL_GetError());
        return 1;
    }
#ifdef __ANDROID__
    input_ready = SDL_CreateSemaphore(0);
#endif
    SDL_AddEventWatch(lifecycle, NULL);
#ifdef MOI_MACOS
    if (smoke) SDL_Log("moi: video driver %s", SDL_GetCurrentVideoDriver());
#endif
    int status = 1;
#ifndef __ANDROID__
    SDL_WindowFlags flags = SDL_WINDOW_HIDDEN;
#ifdef MOI_MACOS
    flags |= SDL_WINDOW_HIGH_PIXEL_DENSITY;
#endif
    window = SDL_CreateWindow(MOI_TITLE, 360, 640, flags);
#else
    window = SDL_CreateWindow(MOI_TITLE, 360, 640, smoke ? SDL_WINDOW_HIDDEN : 0);
#endif
    const char *choice = SDL_GetHint("MOI_RENDERER");
    renderer = window ? create_renderer(choice ? choice : MOI_RENDERER) : NULL;
    if (renderer
        && SDL_SetRenderLogicalPresentation(renderer, 360, 640, SDL_LOGICAL_PRESENTATION_LETTERBOX)) {
        moi_canvas_init(window, renderer);
#ifdef MOI_CAMERA
        moi_camera_rebind(renderer);
#endif
        moi_media_init(renderer);
        moi_ui_init(window, renderer);
        SDL_SetRenderVSync(renderer, 1);
        status = run_chez();
    } else SDL_Log("SDL display failed: %s", SDL_GetError());
#ifdef MOI_SESSION
    extern void moi_session_shutdown(void);
    moi_session_shutdown();
#endif
    SDL_RemoveEventWatch(lifecycle, NULL);
#ifdef __ANDROID__
    SDL_LockSpinlock(&link_lock);
    SDL_DestroySemaphore(input_ready);
    input_ready = NULL;
    SDL_UnlockSpinlock(&link_lock);
#endif
#ifdef MOI_CAMERA
    moi_camera_close();
#endif
    moi_peripherals_close();
    moi_sensor_close();
    moi_documents_shutdown();
    moi_menus_shutdown();
    moi_windows_shutdown();
    moi_ui_destroy();
    moi_media_clear();
    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_LockSpinlock(&link_lock);
    link_count = link_head = 0;
    SDL_UnlockSpinlock(&link_lock);
    SDL_Quit();
    return status;
}
