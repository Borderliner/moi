#include "../platform.h"

void moi_haptic(void) {}
int moi_request_permission(const char *name) {
    (void)name;
    return 0;
}

int moi_permission_result(void) { return 0; }
