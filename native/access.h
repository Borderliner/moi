#pragma once
#include <SDL3/SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { MOI_LABEL, MOI_BUTTON, MOI_CHECKBOX, MOI_FIELD, MOI_SCROLL };
enum { MOI_ENABLED = 1, MOI_FOCUSED = 2, MOI_SELECTED = 4, MOI_CHECKED = 8,
       MOI_BACKWARD = 16, MOI_FORWARD = 32, MOI_SECRET = 64, MOI_MULTILINE = 128,
       MOI_INVALID = 256 };

typedef struct {
    int id, role, flags;
    SDL_Rect bounds;
    char *name, *value;
} MoiItem;

// Called on the SDL thread. Copy any snapshot data retained by the OS.
void moi_access_publish(SDL_Window *window, const MoiItem *items, int count);
void moi_access_close(void);
// Platform callbacks enqueue an SDL event. Only the main loop enters Chez.
bool moi_access_action(int id, bool activate);

#ifdef __cplusplus
}
#endif
