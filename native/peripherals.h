#pragma once
#include <SDL3/SDL.h>

void moi_peripherals_register(void);
void moi_peripherals_close(void);
#ifdef MOI_GAMEPAD
void moi_gamepad_register(void);
void moi_gamepad_close(void);
void moi_pad_close(SDL_JoystickID id);
#endif
