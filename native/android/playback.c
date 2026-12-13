#include <jni.h>
#include "../playback.h"

static jclass bridge;
static jmethodID command, display;

static jclass find_player(JNIEnv *env, jobject activity) {
    if (!activity) return NULL;
    jclass owner = (*env)->GetObjectClass(env, activity);
    jmethodID getter = (*env)->GetMethodID(env, owner, "getClassLoader", "()Ljava/lang/ClassLoader;");
    jobject loader = getter ? (*env)->CallObjectMethod(env, activity, getter) : NULL;
    if (!loader) return NULL;
    jclass cls = (*env)->GetObjectClass(env, loader);
    jmethodID load = (*env)->GetMethodID(env, cls, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
    jstring name = (*env)->NewStringUTF(env, "org.moi.scheme.Playback");
    return load && name ? (*env)->CallObjectMethod(env, loader, load, name) : NULL;
}

static bool ready(JNIEnv *env) {
    if (bridge) return true;
    jclass player = find_player(env, SDL_GetAndroidActivity());
    if (!player) return false;
    command = (*env)->GetStaticMethodID(env, player, "call", "(Landroid/app/Activity;I[BD)D");
    display = (*env)->GetStaticMethodID(env, player, "display", "(IIII)V");
    if (command && display) bridge = (*env)->NewGlobalRef(env, player);
    return bridge != NULL;
}

static double finish(JNIEnv *env, double value, double fallback) {
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        value = fallback;
    }
    (*env)->PopLocalFrame(env, NULL);
    return value;
}

#ifdef MOI_CINEMA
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
#endif

// Worker threads use local references only, independent of the playback bridge.
static int metadata(void *buffer, int length, int capacity, int side) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 16) < 0) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jclass player = find_player(env, activity);
    jmethodID lookup = player ? (*env)->GetStaticMethodID(env, player, "metadata",
        "(Landroid/app/Activity;[BI)[B") : NULL;
    jbyteArray uri = lookup ? (*env)->NewByteArray(env, length) : NULL;
    if (!uri) return (int)finish(env, 0, 0);
    (*env)->SetByteArrayRegion(env, uri, 0, length, buffer);
    jbyteArray result = (*env)->CallStaticObjectMethod(env, player, lookup, activity, uri, side);
    int size = result ? (*env)->GetArrayLength(env, result) : 0;
    if (size > capacity || (side > 0 && size != capacity)) size = 0;
    if (size) (*env)->GetByteArrayRegion(env, result, 0, size, buffer);
    return (int)finish(env, size, 0);
}

#ifdef MOI_CINEMA
int moi_cinema_resolve(void *buffer, int length, int mode) {
    return metadata(buffer, length, 16384, -mode);
}
#endif

int moi_player_name(void *buffer, int length, int capacity) {
    return metadata(buffer, length, capacity, 0);
}

int moi_player_cover(void *buffer, int length, int side) {
    if (side < 1 || side > 1024) return 0;
    return metadata(buffer, length, side * side * 4, side) > 0;
}

double moi_player_command(int op, const char *path, double value) {
    double fail = op == STATE ? FAILED_MEDIA : 0;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 16) < 0) return fail;
    double result = fail;
    if (ready(env)) {
        jbyteArray bytes = NULL;
        jobject activity = NULL;
        if (op == CINEMA || op == LIGHT) activity = SDL_GetAndroidActivity();
        if (op == LOAD) {
            activity = SDL_GetAndroidActivity();
            int len = (int)SDL_strlen(path);
            bytes = (*env)->NewByteArray(env, len);
            if (!bytes) return finish(env, fail, fail);
            (*env)->SetByteArrayRegion(env, bytes, 0, len, (const jbyte *)path);
        }
        result = (*env)->CallStaticDoubleMethod(env, bridge, command, activity, op, bytes, value);
    }
    return finish(env, result, fail);
}

void moi_player_reset(void) {}

int moi_player_display(SDL_Renderer *renderer, const SDL_FRect *rect) {
    if (!bridge) return 0;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    float left, top, right, bottom;
    if (!env || !SDL_RenderCoordinatesToWindow(renderer, rect->x, rect->y, &left, &top) ||
        !SDL_RenderCoordinatesToWindow(renderer, rect->x + rect->w, rect->y + rect->h, &right, &bottom) ||
        (*env)->PushLocalFrame(env, 4) < 0) return 0;
    (*env)->CallStaticVoidMethod(env, bridge, display, (int)SDL_roundf(left), (int)SDL_roundf(top),
        (int)SDL_roundf(right-left), (int)SDL_roundf(bottom-top));
    return (int)finish(env, 1, 0);
}
