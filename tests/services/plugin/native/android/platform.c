#include <android/log.h>
int add_two(int n) {
    __android_log_write(ANDROID_LOG_DEBUG, "test-plugin", "bridge");
    return n + 2;
}
