#include <SDL3/SDL.h>
#include "platform/platform.h"
#include "platform/android/bridge.h"

enum { IDLE, REQUESTING, APPROVED, REJECTED, CAPTURE_PROMPT };
static SDL_AtomicInt permission;

#ifdef MOI_CAMERA
int moi_camera_permission_status(void) {
    if (SDL_GetAtomicInt(&permission) != IDLE) return MOI_BUSY;
    JNIEnv *env = moi_jni_begin(4);
    if (!env) return MOI_UNAVAILABLE;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID check = moi_jni_method(env, activity, "checkSelfPermission", "(Ljava/lang/String;)I");
    jstring name = check ? (*env)->NewStringUTF(env, "android.permission.CAMERA") : NULL;
    int status = MOI_UNAVAILABLE;
    if (name) status = (*env)->CallIntMethod(env, activity, check, name) == 0 ? MOI_GRANTED : MOI_DENIED;
    return moi_jni_end(env) ? status : MOI_UNAVAILABLE;
}

int moi_request_camera_permission(void) { return moi_request_permission("android.permission.CAMERA"); }

// Capture owns its own result, but shares the one OS prompt slot.
int moi_claim_camera_prompt(void) {
    return SDL_CompareAndSwapAtomicInt(&permission, IDLE, CAPTURE_PROMPT);
}
void moi_finish_camera_prompt(void) {
    SDL_CompareAndSwapAtomicInt(&permission, CAPTURE_PROMPT, IDLE);
}
#endif

int moi_system_action(int op, int id, const char *first, const char *second) {
    JNIEnv *env = moi_jni_begin(6);
    if (!env) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID send = moi_jni_method(env, activity, "systemAction", "(II[B[B)I");
    jbyteArray a = send ? moi_jni_bytes(env, first, SDL_strlen(first)) : NULL;
    jbyteArray b = a ? moi_jni_bytes(env, second, SDL_strlen(second)) : NULL;
    int result = b ? (*env)->CallIntMethod(env, activity, send, op, id, a, b) : 0;
    return moi_jni_end(env) ? result : 0;
}

int moi_put_html(const char *plain, const char *html) { return moi_system_action(0, 0, plain, html); }
char *moi_read_html(void) {
    JNIEnv *env = moi_jni_begin(4);
    if (!env) return NULL;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID read = moi_jni_method(env, activity, "readHtml", "()[B");
    jbyteArray bytes = read ? (*env)->CallObjectMethod(env, activity, read) : NULL;
    char *result = NULL;
    if (bytes && !(*env)->ExceptionCheck(env)) {
        int n = (*env)->GetArrayLength(env, bytes);
        if (n <= 16777216 && (result = SDL_malloc(n+1))) {
            (*env)->GetByteArrayRegion(env, bytes, 0, n, (jbyte *)result);
            result[n] = 0;
        }
    }
    if (!moi_jni_end(env)) { SDL_free(result); return NULL; }
    return result;
}

double moi_platform_preference(int kind) {
    JNIEnv *env = moi_jni_begin(4);
    if (!env) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID query = moi_jni_method(env, activity, "systemPreference", "(I)D");
    double value = query ? (*env)->CallDoubleMethod(env, activity, query, kind) : 0;
    return moi_jni_end(env) ? value : 0;
}

int moi_ui_reduced(void) {
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return 0;
    jclass cls = (*env)->FindClass(env, "android/animation/ValueAnimator");
    jmethodID method = cls ? (*env)->GetStaticMethodID(env, cls, "areAnimatorsEnabled", "()Z") : NULL;
    jboolean enabled = method ? (*env)->CallStaticBooleanMethod(env, cls, method) : JNI_TRUE;
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        enabled = JNI_TRUE;
    }
    if (cls) (*env)->DeleteLocalRef(env, cls);
    return !enabled;
}

void moi_haptic(void) {
    JNIEnv *env = moi_jni_begin(4);
    if (!env) return;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID tap = moi_jni_method(env, activity, "tapFeedback", "()V");
    if (tap) (*env)->CallVoidMethod(env, activity, tap);
    if (!moi_jni_end(env)) SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: haptics unavailable");
}

// No callback crosses into Scheme. One outstanding request, including the
// window between receiving a result and consuming it on the SDL thread.
static void SDLCALL answered(void *data, const char *name, bool granted) {
    (void)data;
    (void)name;
    SDL_SetAtomicInt(&permission, granted ? APPROVED : REJECTED);
}

int moi_request_permission(const char *name) {
    if (!SDL_CompareAndSwapAtomicInt(&permission, IDLE, REQUESTING)) return -1;
    if (SDL_RequestAndroidPermission(name, answered, NULL)) return 1;
    SDL_SetAtomicInt(&permission, IDLE);
    return 0;
}

int moi_permission_result(void) {
    int result = SDL_GetAtomicInt(&permission);
    if (result != APPROVED && result != REJECTED) return 0;
    SDL_SetAtomicInt(&permission, IDLE);
    return result == APPROVED ? 1 : -1;
}
