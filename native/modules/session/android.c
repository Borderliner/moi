#include <SDL3/SDL.h>
#include <jni.h>
#include <scheme.h>

// Only the app thread calls Java. Audio focus, service and media callbacks
// enqueue commands in Java and never enter Chez or the decoder directly.
static Sint64 session_call(int op, const Uint8 *data, int size, double a, double b, double c) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 10) < 0) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jlong value = 0;
    if (activity) {
        jclass owner = (*env)->GetObjectClass(env, activity);
        jmethodID getter = (*env)->GetMethodID(env, owner, "getClassLoader", "()Ljava/lang/ClassLoader;");
        jobject loader = getter ? (*env)->CallObjectMethod(env, activity, getter) : NULL;
        if (loader) {
            jclass cls = (*env)->GetObjectClass(env, loader);
            jmethodID load = (*env)->GetMethodID(env, cls, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
            jstring name = load ? (*env)->NewStringUTF(env, "org.moi.scheme.MoiMediaService") : NULL;
            jclass service = name ? (*env)->CallObjectMethod(env, loader, load, name) : NULL;
            jmethodID call = service ? (*env)->GetStaticMethodID(env, service,
                "call", "(Landroid/app/Activity;I[BDDD)J") : NULL;
            if (call) {
                jbyteArray bytes = size ? (*env)->NewByteArray(env, size) : NULL;
                if (bytes) (*env)->SetByteArrayRegion(env, bytes, 0, size, (const jbyte *)data);
                if ((!size || bytes) && !(*env)->ExceptionCheck(env))
                    value = (*env)->CallStaticLongMethod(env, service, call, activity, op, bytes, a, b, c);
            }
        }
    }
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        value = 0;
    }
    (*env)->PopLocalFrame(env, NULL);
    return value;
}

void moi_session_register(void) {
    Sforeign_symbol("moi_session_call", (void *)session_call);
}
void moi_session_shutdown(void) { session_call(4, NULL, 0, 0, 0, 0); }
