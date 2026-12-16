#pragma once
#include <SDL3/SDL.h>

void moi_modules_register(void);
void moi_modules_bind_renderer(SDL_Renderer *renderer);
void moi_modules_device_removed(const SDL_Event *event);
void moi_devices_close(void);
void moi_modules_shutdown(void);
