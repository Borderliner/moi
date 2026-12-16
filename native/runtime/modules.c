#include "runtime/modules.h"
#include <scheme.h>
#include "input/clipboard.h"
#include "platform/platform.h"
#ifdef MOI_GAMEPAD
#include "modules/gamepad/gamepad.h"
#endif
#ifdef MOI_CAMERA
#include "modules/camera/camera.h"
#endif
#ifdef MOI_NETWORK
void moi_network_register(void);
#endif
#ifdef MOI_DATABASE
void moi_database_register(void);
#endif

#ifdef MOI_SESSION
void moi_session_register(void);
void moi_session_shutdown(void);
#endif

// Static build information only. No device discovery or module startup.
static const char *system_info(void) {
    return
#if defined(__ANDROID__)
        "android"
#elif defined(_WIN32)
        "windows"
#elif defined(MOI_LINUX)
        "linux"
#elif defined(MOI_MACOS)
        "macos"
#else
#error Missing moi platform identifier
#endif
#ifdef MOI_CAMERA
        " camera"
#endif
#ifdef MOI_GAMEPAD
        " gamepad"
#endif
#ifdef MOI_DATABASE
        " database"
#endif
#ifdef MOI_IMAGES
        " images"
#endif
#ifdef MOI_NETWORK
        " network"
#endif
#ifdef MOI_SESSION
        " session"
#endif
        ;
}

void moi_modules_register(void) {
    Sforeign_symbol("moi_system_info", (void *)system_info);
    Sforeign_symbol("moi_peripherals_close", (void *)moi_devices_close);
    moi_clipboard_register();
#ifdef MOI_SESSION
    moi_session_register();
#endif
#ifdef MOI_NETWORK
    moi_network_register();
#endif
#ifdef MOI_DATABASE
    moi_database_register();
#endif
#ifdef MOI_CAMERA
    moi_camera_register();
#endif
#ifdef MOI_GAMEPAD
    moi_gamepad_register();
#endif
}

void moi_modules_bind_renderer(SDL_Renderer *renderer) {
#ifdef MOI_CAMERA
    moi_camera_rebind(renderer);
#else
    (void)renderer;
#endif
}

void moi_modules_device_removed(const SDL_Event *event) {
    (void)event;
#ifdef MOI_CAMERA
    if (event->type == SDL_EVENT_CAMERA_DEVICE_REMOVED) moi_camera_removed(event->cdevice.which);
#endif
#ifdef MOI_GAMEPAD
    if (event->type == SDL_EVENT_GAMEPAD_REMOVED) moi_pad_close(event->gdevice.which);
#endif
}

// Suspension, live replacement and shutdown can all reach this path.
// Close idempotently and leave background playback alive through suspension.
void moi_devices_close(void) {
#ifdef MOI_CAMERA
    moi_camera_close();
#endif
#ifdef MOI_GAMEPAD
    moi_gamepad_close();
#endif
    moi_clipboard_close();
    moi_sensor_close();
}

void moi_modules_shutdown(void) {
#ifdef MOI_SESSION
    moi_session_shutdown();
#endif
    moi_devices_close();
}
