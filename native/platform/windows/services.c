#include "platform/platform.h"
#include <windows.h>

int moi_ui_reduced(void) {
    BOOL enabled = TRUE;
    return SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &enabled, 0) && !enabled;
}

void moi_haptic(void) {}
int moi_request_permission(const char *name) {
    (void)name;
    return 0;
}

int moi_permission_result(void) { return 0; }
