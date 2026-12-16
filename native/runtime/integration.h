#pragma once
#include <SDL3/SDL.h>
#ifdef __cplusplus
extern "C" {
#endif

enum MoiAction { MOI_PUT_HTML, MOI_NOTICE_STATUS, MOI_NOTICE_REQUEST, MOI_NOTIFY, MOI_CANCEL_NOTICE, MOI_SHARE };
// Only internal constant formats and integer IDs enter the event reader.
void moi_post_action(const char *format, int id);
bool moi_next_action(void);
int moi_system_action(int op, int id, const char *first, const char *second);
#ifdef __cplusplus
}
#endif
