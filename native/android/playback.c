#include <jni.h>
#include "../playback.h"

static jclass bridge;
static jmethodID command, display;

static bool ready(JNIEnv *env) {
    if (bridge) return true;
    jobject activity = SDL_GetAndroidActivity();
    if (!activity) return false;
    jclass owner = (*env)->GetObjectClass(env, activity);
    jmethodID getter = (*env)->GetMethodID(env, owner, "getClassLoader", "()Ljava/lang/ClassLoader;");
    jobject loader = getter ? (*env)->CallObjectMethod(env, activity, getter) : NULL;
    if (!loader) return false;
    jclass cls = (*env)->GetObjectClass(env, loader);
    jmethodID load = (*env)->GetMethodID(env, cls, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
    jstring name = (*env)->NewStringUTF(env, "org.moi.scheme.Playback");
    jclass player = load && name ? (*env)->CallObjectMethod(env, loader, load, name) : NULL;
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

double moi_player_command(int op, const char *path, double value) {
    double fail = op == STATE ? FAILED_MEDIA : 0;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 16) < 0) return fail;
    double result = fail;
    if (ready(env)) {
        jbyteArray bytes = NULL;
        jobject activity = NULL;
        if (op == CINEMA) activity = SDL_GetAndroidActivity();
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
