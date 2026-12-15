#pragma once
#include <SDL3/SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { MOI_LABEL, MOI_BUTTON, MOI_CHECKBOX, MOI_FIELD, MOI_SCROLL,
       MOI_SWITCH, MOI_RADIO, MOI_SLIDER, MOI_PROGRESS, MOI_CHOICE };
enum { MOI_ENABLED = 1, MOI_FOCUSED = 2, MOI_SELECTED = 4, MOI_CHECKED = 8,
       MOI_BACKWARD = 16, MOI_FORWARD = 32, MOI_SECRET = 64, MOI_MULTILINE = 128,
       MOI_INVALID = 256 };

typedef struct {
    int id, role, flags;
    SDL_Rect bounds;
    char *name, *value;
    float minimum, maximum, current;
} MoiItem;

// Called on the SDL thread. Copy any snapshot data retained by the OS.
void moi_access_publish(SDL_Window *window, const MoiItem *items, int count);
void moi_access_close(void);
#ifdef MOI_LINUX
bool moi_access_pump(void);
#endif
// Platform callbacks enqueue an SDL event. Only the main loop enters Chez.
bool moi_access_action(int id, bool activate);
bool moi_access_progress(int id, float value);

#ifdef __cplusplus
}
#endif
