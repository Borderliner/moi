#pragma once
#include <SDL3/SDL.h>
#ifdef __cplusplus
extern "C" {
#endif
// Shared with (moi playback) and the Android main-looper bridge.
enum { STOP, LOAD, PLAY, PAUSE, SEEK, VOLUME, POSITION, DURATION, STATE, WIDTH, HEIGHT, RATE, CINEMA, LIGHT = 18 };
enum { EMPTY, LOADING, PAUSED, PLAYING, ENDED, FAILED_MEDIA };
double moi_player_command(int op, const char *path, double value);
int moi_player_directory(void *buffer, int length, int capacity, int versioned);
int moi_player_tags(void *buffer, int length, int capacity);
int moi_player_cover(void *buffer, int length, int side);
int moi_player_display(SDL_Renderer *renderer, const SDL_FRect *rect);
void moi_player_reset(void);
#ifdef _WIN32
extern float moi_player_gain;
#endif
void moi_playback_register(SDL_Window *window);
void moi_playback_close(void);
typedef struct MoiPlaybackV1 {
    double (*command)(int op, const char *path, double value);
    int (*display)(SDL_Renderer *renderer, const SDL_FRect *rect);
    void (*close)(void);
} MoiPlaybackV1;
#ifdef __cplusplus
}
#endif
