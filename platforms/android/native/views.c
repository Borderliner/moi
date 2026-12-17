#include "bridge.h"
#include "runtime/events.h"

// Byte arrays preserve standard UTF-8, including non-BMP characters, in both
// directions. No JNI reference or Scheme value crosses a thread boundary.
int moi_view_scene(const unsigned char *data, int length) {
    if (!data || length <= 0 || length > 262144) return 0;
    JNIEnv *env = moi_jni_begin(5);
    if (!env) return 0;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID send = moi_jni_method(env, activity, "publishViews", "([B)V");
    jbyteArray bytes = send ? (*env)->NewByteArray(env, length) : NULL;
    if (bytes) {
        (*env)->SetByteArrayRegion(env, bytes, 0, length, (const jbyte *)data);
        if (!(*env)->ExceptionCheck(env)) (*env)->CallVoidMethod(env, activity, send, bytes);
    }
    return moi_jni_end(env) && bytes != NULL;
}

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiViews_post(
    JNIEnv *env, jclass cls, jbyteArray bytes) {
    (void)cls;
    char text[MOI_VIEW_MESSAGE];
    int length = bytes ? (*env)->GetArrayLength(env, bytes) : 0;
    if (length <= 0 || length >= MOI_VIEW_MESSAGE) return JNI_FALSE;
    (*env)->GetByteArrayRegion(env, bytes, 0, length, (jbyte *)text);
    if ((*env)->ExceptionCheck(env)) return JNI_FALSE;
    text[length] = 0;
    return moi_post_view(text);
}
