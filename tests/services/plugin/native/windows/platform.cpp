#include <windows.h>
#include <timeapi.h>
#include "moi_plugin.h"
extern "C" int add_two(int n) {
    (void)timeGetTime();
    return n + 2;
}
