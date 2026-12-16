#pragma once
#include "moi_plugin.h"

#ifdef __cplusplus
extern "C" {
#endif

// ABI 1 for a native plugin declaring role "playback". Times are seconds.
// LOAD receives a borrowed path and a nonzero value for a bundled asset.
enum {
    MOI_PLAYBACK_STOP = 0, MOI_PLAYBACK_LOAD, MOI_PLAYBACK_PLAY, MOI_PLAYBACK_PAUSE,
    MOI_PLAYBACK_SEEK, MOI_PLAYBACK_VOLUME, MOI_PLAYBACK_POSITION, MOI_PLAYBACK_DURATION,
    MOI_PLAYBACK_STATE, MOI_PLAYBACK_WIDTH, MOI_PLAYBACK_HEIGHT, MOI_PLAYBACK_RATE
};
enum {
    MOI_PLAYBACK_EMPTY = 0, MOI_PLAYBACK_LOADING, MOI_PLAYBACK_PAUSED,
    MOI_PLAYBACK_PLAYING, MOI_PLAYBACK_ENDED, MOI_PLAYBACK_FAILED
};

typedef struct MoiPlaybackV1 {
    double (*command)(int op, const char *path, double value);
    int (*display)(SDL_Renderer *renderer, const SDL_FRect *rect);
    void (*close)(void);
} MoiPlaybackV1;

enum {
    MOI_PICK_MEDIA = 0, MOI_PICK_PLAYLIST, MOI_SAVE_PLAYLIST, MOI_PICK_SUBTITLE, MOI_PICK_FOLDER
};
enum { MOI_WINDOW_TOGGLE_ON_TOP = 0, MOI_WINDOW_QUIT };
enum {
    MOI_DOCUMENT_RETAIN = 1, MOI_DOCUMENT_RELATIVE, MOI_DOCUMENT_PICK_FOLDER,
    MOI_DOCUMENT_FOLDER_RESULT, MOI_DOCUMENT_BUFFER_SIZE = 16384
};

// The host owns the table for the lifetime of the process. Use on the SDL
// thread. resolve is Android-only and accepts a UTF-8 input of length bytes
// in a buffer of at least max(length, MOI_DOCUMENT_BUFFER_SIZE) bytes.
typedef struct {
    float (*gain)(void);
    int (*pick)(int mode);
    void (*window)(int action);
    int (*resolve)(void *buffer, int length, int mode);
    double (*extension)(int op, const char *text, double value);
} MoiPlaybackHostV1;

const MoiPlaybackHostV1 *moi_playback_host_v1(void);

#ifdef __cplusplus
}
#endif
