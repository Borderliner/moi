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
JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_shareResult(JNIEnv *env, jclass cls, jint result) {
    moi_post_action(result == 1 ? "(share selected)" :
                    result == 2 ? "(share cancelled)" : "(share failed)", 0);
}
