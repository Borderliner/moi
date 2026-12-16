#include "runtime/modules.h"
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

void moi_modules_register(SDL_Window *window) {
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
