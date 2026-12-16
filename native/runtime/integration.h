#pragma once
#include <SDL3/SDL.h>
#ifdef __cplusplus
extern "C" {
#endif

enum MoiAction { MOI_PUT_HTML, MOI_NOTICE_STATUS, MOI_NOTICE_REQUEST, MOI_NOTIFY, MOI_CANCEL_NOTICE, MOI_SHARE };
// Only internal constant formats and integer IDs enter the event reader.
void moi_post_action(const char *format, int id);
bool moi_next_action(void);

enum MoiMenuKind { MOI_BAR, MOI_CONTEXT, MOI_TRAY };
typedef struct { int id; char *name; } MoiMenuItem;
bool moi_native_menu(int kind, const char *title, const MoiMenuItem *items, int count);
#ifdef MOI_LINUX
bool moi_menu_pump(void);
#endif
void moi_menus_register(void);
void moi_menus_shutdown(void);
int moi_system_action(int op, int id, const char *first, const char *second);
#ifdef __cplusplus
}
#endif
