#pragma once
#include "moi_playback.h"
#ifdef __cplusplus
extern "C" {
#endif
// Shared with (moi playback) and the Android main-looper bridge.
enum {
    STOP = MOI_PLAYBACK_STOP, LOAD = MOI_PLAYBACK_LOAD, PLAY = MOI_PLAYBACK_PLAY,
    PAUSE = MOI_PLAYBACK_PAUSE, SEEK = MOI_PLAYBACK_SEEK, VOLUME = MOI_PLAYBACK_VOLUME,
    POSITION = MOI_PLAYBACK_POSITION, DURATION = MOI_PLAYBACK_DURATION,
    STATE = MOI_PLAYBACK_STATE, WIDTH = MOI_PLAYBACK_WIDTH, HEIGHT = MOI_PLAYBACK_HEIGHT,
    RATE = MOI_PLAYBACK_RATE, CINEMA = 12, LIGHT = 18
};
enum {
    EMPTY = MOI_PLAYBACK_EMPTY, LOADING = MOI_PLAYBACK_LOADING, PAUSED = MOI_PLAYBACK_PAUSED,
    PLAYING = MOI_PLAYBACK_PLAYING, ENDED = MOI_PLAYBACK_ENDED, FAILED_MEDIA = MOI_PLAYBACK_FAILED
};
double moi_player_command(int op, const char *path, double value);
int moi_player_directory(void *buffer, int length, int capacity, int versioned);
int moi_player_tags(void *buffer, int length, int capacity);
int moi_player_cover(void *buffer, int length, int side);
int moi_player_display(SDL_Renderer *renderer, const SDL_FRect *rect);
void moi_player_reset(void);
#ifndef __ANDROID__
extern float moi_player_gain;
#endif
void moi_playback_register(SDL_Window *window);
void moi_playback_close(void);
#ifdef __cplusplus
}
#endif
