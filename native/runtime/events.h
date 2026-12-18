#pragma once
#include <SDL3/SDL.h>

#define MOI_LINK_LENGTH 2048
#define MOI_ACTION_SIZE 128

void moi_events_start(void);
void moi_wake(void);
void moi_events_stop(void);
void moi_queue_link(const char *uri);
void moi_queue_document(const char *locator);
const char *moi_link(void);
bool moi_events_pending(void);
int moi_events_next(char *action);
bool moi_events_wake(const SDL_Event *event);
#ifdef MOI_EMBEDDED_VIEWS
#define MOI_VIEW_MESSAGE 4096
bool moi_post_view(const char *text);
const char *moi_view_event(void);
int moi_view_scene(const unsigned char *data, int length);
#endif
#ifdef __ANDROID__
void moi_notify_input(void);
bool moi_arm_wait(void);
void moi_finish_wait(int ms);
#endif

#ifdef MOI_SERVICE_PROBE
int moi_test_events(void);
#endif
