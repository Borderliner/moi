#include "runtime/modules.h"
#include <scheme.h>
#include "input/peripherals.h"
#ifdef MOI_PLAYBACK
#include "modules/playback/playback.h"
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
#ifdef MOI_PLAYBACK
        " playback"
#endif
        ;
}

void moi_modules_register(SDL_Window *window) {
    Sforeign_symbol("moi_system_info", (void *)system_info);
    (void)window;
#ifdef MOI_PLAYBACK
    moi_playback_register(window);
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
