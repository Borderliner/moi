#pragma once
#include <SDL3/SDL.h>

void moi_peripherals_register(void);
void moi_peripherals_close(void);
void moi_pad_close(SDL_JoystickID id);
