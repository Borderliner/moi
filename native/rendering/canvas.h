#pragma once
#include <SDL3/SDL.h>

SDL_Renderer *moi_canvas_renderer(void);
void moi_canvas_enter(SDL_Window *window, SDL_Renderer *renderer);
void moi_canvas_leave(void);
void moi_canvas_init(SDL_Window *window, SDL_Renderer *renderer);
bool moi_canvas_rebind(SDL_Renderer *renderer);
void moi_canvas_resize(void);
bool moi_canvas_contains(float x, float y);
void moi_canvas_register(void);
#ifdef MOI_LINUX
bool moi_resize_capture(void);
#endif
