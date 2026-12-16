#include "platform/android/bridge.h"
#include <scheme.h>

// The app thread polls for media commands every frame. Keep a class
// reference for this host lifetime only. Never retain the Activity or env.
static SDL_ThreadID host;
static jclass service;
static jmethodID call;
static bool resolve(JNIEnv *env, jobject activity) {
    if (service) return true;
    jclass cls = moi_jni_class(env, activity, "org.moi.scheme.MoiMediaService");
    if (!cls) return false;
    call = (*env)->GetStaticMethodID(env, cls, "call", "(Landroid/app/Activity;I[BDDD)J");
    if (call) service = (*env)->NewGlobalRef(env, cls);
    return service != NULL;
}

static Sint64 session_call(int op, const Uint8 *data, int size, double a, double b, double c) {
    if (SDL_GetCurrentThreadID() != host) return 0;
    JNIEnv *env = moi_jni_begin(10);
    if (!env) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jlong value = 0;
    if (activity && resolve(env, activity)) {
        jbyteArray bytes = size ? moi_jni_bytes(env, data, size) : NULL;
        if (!size || bytes)
            value = (*env)->CallStaticLongMethod(env, service, call, activity, op, bytes, a, b, c);
    }
    return moi_jni_end(env) ? value : 0;
}

void moi_session_register(void) {
    host = SDL_GetCurrentThreadID();
    Sforeign_symbol("moi_session_call", (void *)session_call);
}

void moi_session_shutdown(void) {
    if (!service) return;
    session_call(4, NULL, 0, 0, 0, 0);
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (env) (*env)->DeleteGlobalRef(env, service);
    service = NULL;
    call = NULL;
}
