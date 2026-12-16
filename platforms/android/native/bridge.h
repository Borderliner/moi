#pragma once
#include <SDL3/SDL.h>
#include <jni.h>

// The app thread and worker threads must each use their own environment.
// Every successful begin owns one local frame. Clear Java failures here so
// the next independent call on the same thread can still use JNI.
static inline JNIEnv *moi_jni_begin(jint slots) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env) return NULL;
    if ((*env)->PushLocalFrame(env, slots) == 0) return env;
    (*env)->ExceptionClear(env);
    return NULL;
}

static inline bool moi_jni_end(JNIEnv *env) {
    bool ok = !(*env)->ExceptionCheck(env);
    if (!ok) (*env)->ExceptionClear(env);
    (*env)->PopLocalFrame(env, NULL);
    return ok;
}

static inline jmethodID moi_jni_method(JNIEnv *env, jobject object, const char *name, const char *signature) {
    jclass owner = object ? (*env)->GetObjectClass(env, object) : NULL;
    return owner ? (*env)->GetMethodID(env, owner, name, signature) : NULL;
}

// FindClass on a native worker cannot reliably see application classes.
static inline jclass moi_jni_class(JNIEnv *env, jobject activity, const char *name) {
    jmethodID get = moi_jni_method(env, activity, "getClassLoader", "()Ljava/lang/ClassLoader;");
    jobject loader = get ? (*env)->CallObjectMethod(env, activity, get) : NULL;
    if (!loader || (*env)->ExceptionCheck(env)) return NULL;
    jmethodID load = moi_jni_method(env, loader, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
    jstring key = load ? (*env)->NewStringUTF(env, name) : NULL;
    jclass cls = key ? (*env)->CallObjectMethod(env, loader, load, key) : NULL;
    return (*env)->ExceptionCheck(env) ? NULL : cls;
}

// Preserve an empty payload as a zero-length byte array. A missing input
// or failed allocation is distinct from a successful empty transfer.
static inline jbyteArray moi_jni_bytes(JNIEnv *env, const void *input, size_t size) {
    if (size > SDL_MAX_SINT32 || (!input && size)) return NULL;
    jbyteArray bytes = (*env)->NewByteArray(env, (jsize)size);
    if (bytes && size) (*env)->SetByteArrayRegion(env, bytes, 0, (jsize)size, (const jbyte *)input);
    return (*env)->ExceptionCheck(env) ? NULL : bytes;
}
