#pragma once
#include <SDL3/SDL.h>

void moi_camera_register(void);
void moi_camera_rebind(SDL_Renderer *renderer);
void moi_camera_removed(SDL_CameraID id);
void moi_camera_close(void);

// Platform capture drivers return owned RGBA snapshots. Only the SDL thread
// touches surfaces. Asynchronous permission and device events update status.
enum { CLOSED, PENDING, READY, DENIED, DISCONNECTED, UNAVAILABLE, BUSY };
int moi_camera_count(void);
Uint32 moi_camera_id(int index);
const char *moi_camera_name(Uint32 id);
int moi_camera_position(Uint32 id);
int moi_capture_start(Uint32 id, int width, int height);
int moi_capture_status(void);
SDL_Surface *moi_capture_frame(void);
void moi_capture_close(void);
