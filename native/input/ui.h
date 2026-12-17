#pragma once
#include <SDL3/SDL.h>

void moi_ui_init(SDL_Window *window, SDL_Renderer *renderer);
void moi_ui_rebind(SDL_Renderer *renderer);
void moi_ui_register(void);
void moi_ui_suspend(void);
int moi_ui_visible_bottom(void);
const int *moi_ui_insets(void);
int moi_ui_density_dpi(void);
int moi_ui_event(SDL_Event *event);
void moi_ui_destroy(void);
