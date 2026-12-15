#pragma once
#include <SDL3/SDL.h>

void moi_canvas_init(SDL_Window *window, SDL_Renderer *renderer);
bool moi_canvas_rebind(SDL_Renderer *renderer);
void moi_canvas_resize(void);
bool moi_canvas_contains(float x, float y);
void moi_canvas_register(void);
#ifdef MOI_LINUX
bool moi_resize_capture(void);
#endif
