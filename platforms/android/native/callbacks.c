#include "runtime/events.h"
#include "runtime/integration.h"
#include <jni.h>

JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_queueLink(
        JNIEnv *env, jclass cls, jstring value) {
    (void)cls;
    if (!value || (*env)->GetStringLength(env, value) > MOI_LINK_LENGTH) return;
    const char *uri = (*env)->GetStringUTFChars(env, value, NULL);
    if (uri) {
        moi_queue_link(uri);
        (*env)->ReleaseStringUTFChars(env, value, uri);
    }
}
JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_queueDocument(
        JNIEnv *env, jclass cls, jbyteArray utf8) {
    (void)cls;
    if (!utf8) return;
    jsize size = (*env)->GetArrayLength(env, utf8);
    char uri[8193];
    if (size <= 0 || size >= (jsize)sizeof(uri)) return;
    (*env)->GetByteArrayRegion(env, utf8, 0, size, (jbyte *)uri);
    if ((*env)->ExceptionCheck(env)) return;
    uri[size] = 0;
    moi_queue_document(uri);
}
JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_shareResult(JNIEnv *env, jclass cls, jint result) {
    moi_post_action(result == 1 ? "(share selected)" :
                    result == 2 ? "(share cancelled)" : "(share failed)", 0);
}
