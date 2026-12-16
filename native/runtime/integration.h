#pragma once
#include <SDL3/SDL.h>
#ifdef __cplusplus
extern "C" {
#endif

enum MoiAction { MOI_PUT_HTML, MOI_NOTICE_STATUS, MOI_NOTICE_REQUEST, MOI_NOTIFY, MOI_CANCEL_NOTICE };
int moi_system_action(int op, int id, const char *first, const char *second);
#ifdef __cplusplus
}
#endif
