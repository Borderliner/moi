#pragma once
#include "moi_plugin.h"

void moi_plugins_init(SDL_Window *window);
void moi_plugins_active(bool foreground);
bool moi_plugins_event(const SDL_Event *event);
bool moi_plugins_redraw(void);
void moi_plugins_draw(SDL_Renderer *renderer);
void moi_plugins_reset(void);
void moi_plugins_close(void);

const struct MoiPlaybackV1 *moi_plugins_playback(void);
