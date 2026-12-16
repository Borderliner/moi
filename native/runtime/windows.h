#pragma once
#include <SDL3/SDL.h>

void moi_windows_register(SDL_Window *main);
void moi_windows_shutdown(void);
// A negative result leaves the event for the primary input pipeline.
int moi_windows_pending(void);
int moi_windows_event(const SDL_Event *event);
SDL_Window *moi_primary_window(void);
