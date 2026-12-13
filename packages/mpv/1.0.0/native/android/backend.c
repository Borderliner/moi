#include <jni.h>
#include <SDL3/SDL.h>
#include <mpv/client.h>
#include <unistd.h>

// This build of libass has no Android system font provider. Expose a small
// selection of system fonts without loading the entire /system/fonts tree.
void moi_cinema_android_fonts(mpv_handle *player) {
    const char *root = SDL_GetAndroidCachePath();
    if (!root) return;
    char dir[1024], path[1200], src[200];
    SDL_snprintf(dir, sizeof(dir), "%s/moi-mpv/fonts", root);
    if (!SDL_CreateDirectory(dir)) return;
    const char *names[] = { "Roboto-Regular.ttf", "RobotoStatic-Regular.ttf",
        "NotoNaskhArabic-Regular.ttf", "NotoSansArabic-Regular.ttf", "DroidSansMono.ttf" };
    for (int i = 0; i < SDL_arraysize(names); ++i) {
        SDL_snprintf(src, sizeof(src), "/system/fonts/%s", names[i]);
        SDL_snprintf(path, sizeof(path), "%s/%s", dir, names[i]);
        if (access(src, R_OK) == 0 && access(path, F_OK) != 0) symlink(src, path);
    }
    mpv_set_option_string(player, "sub-fonts-dir", dir);
    mpv_set_option_string(player, "osd-fonts-dir", dir);
    mpv_set_option_string(player, "sub-font", "Roboto");
    mpv_set_option_string(player, "osd-font", "Roboto");
}

// FFmpeg needs the VM to use Android's MediaCodec decoders.
extern int av_jni_set_java_vm(void *vm, void *log_ctx);
void moi_cinema_android_init(void) {
    JavaVM *vm = NULL;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (env && (*env)->GetJavaVM(env, &vm) == JNI_OK)
        av_jni_set_java_vm(vm, NULL);
}
