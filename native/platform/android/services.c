#include <SDL3/SDL.h>
#include "platform/platform.h"
#include <jni.h>

enum { IDLE, REQUESTING, APPROVED, REJECTED, CAPTURE_PROMPT };
static SDL_AtomicInt permission;

#ifdef MOI_CAMERA
int moi_camera_permission_status(void) {
    if (SDL_GetAtomicInt(&permission) != IDLE) return MOI_BUSY;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 4) < 0) return MOI_UNAVAILABLE;
    jobject activity = SDL_GetAndroidActivity();
    jclass cls = activity ? (*env)->GetObjectClass(env, activity) : NULL;
    jmethodID check = cls ? (*env)->GetMethodID(env, cls, "checkSelfPermission", "(Ljava/lang/String;)I") : NULL;
    jstring name = check ? (*env)->NewStringUTF(env, "android.permission.CAMERA") : NULL;
    int status = MOI_UNAVAILABLE;
    if (name) status = (*env)->CallIntMethod(env, activity, check, name) == 0 ? MOI_GRANTED : MOI_DENIED;
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        status = MOI_UNAVAILABLE;
    }
    (*env)->PopLocalFrame(env, NULL);
    return status;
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

double moi_platform_preference(int kind) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 4) < 0) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jclass cls = activity ? (*env)->GetObjectClass(env, activity) : NULL;
    jmethodID query = cls ? (*env)->GetMethodID(env, cls, "systemPreference", "(I)D") : NULL;
    double value = query ? (*env)->CallDoubleMethod(env, activity, query, kind) : 0;
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        value = 0;
    }
    (*env)->PopLocalFrame(env, NULL);
    return value;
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
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return;
    jobject activity = (jobject)SDL_GetAndroidActivity();
    if (!activity) return;
    jclass cls = (*env)->GetObjectClass(env, activity);
    jmethodID tap = cls ? (*env)->GetMethodID(env, cls, "tapFeedback", "()V") : NULL;
    if (tap) (*env)->CallVoidMethod(env, activity, tap);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: haptics unavailable");
    }
    if (cls) (*env)->DeleteLocalRef(env, cls);
    (*env)->DeleteLocalRef(env, activity);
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
