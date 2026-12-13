#pragma once
#include <SDL3/SDL.h>
#ifdef __cplusplus
extern "C" {
#endif
// Shared with (moi playback) and the Android main-looper bridge.
enum { STOP, LOAD, PLAY, PAUSE, SEEK, VOLUME, POSITION, DURATION, STATE, WIDTH, HEIGHT, RATE, CINEMA, LIGHT = 18 };
enum { EMPTY, LOADING, PAUSED, PLAYING, ENDED, FAILED_MEDIA };
double moi_player_command(int op, const char *path, double value);
int moi_player_cover(void *buffer, int length, int side);
int moi_player_display(SDL_Renderer *renderer, const SDL_FRect *rect);
void moi_player_reset(void);
#ifdef _WIN32
extern float moi_player_gain;
#endif
void moi_playback_register(SDL_Window *window);
void moi_playback_close(void);
#ifdef MOI_CINEMA
void moi_cinema_register(void);
void moi_cinema_keys(void *handle);
bool moi_cinema_key_event(const SDL_Event *event);
bool moi_cinema_redraw(void);
void moi_cinema_close(void);
void moi_cinema_reset(void);
int moi_cinema_display(SDL_Renderer *renderer, const SDL_FRect *rect);
double moi_cinema_command(int op, const char *path, double value);
#endif
#ifdef __cplusplus
}
#endif
