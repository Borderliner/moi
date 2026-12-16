#include <SDL3/SDL.h>
#include "platform/android/bridge.h"
#include "modules/network/network.h"

static int copy_result(JNIEnv *env, jobject obj, jclass cls, const char *name,
                       unsigned char **bytes, int *size) {
    jfieldID field = (*env)->GetFieldID(env, cls, name, "[B");
    jbyteArray arr = field ? (*env)->GetObjectField(env, obj, field) : NULL;
    if (!arr) return 0;
    *size = (*env)->GetArrayLength(env, arr);
    if (*size) {
        *bytes = malloc(*size);
        if (!*bytes) return 0;
        (*env)->GetByteArrayRegion(env, arr, 0, *size, (jbyte *)*bytes);
    }
    return !(*env)->ExceptionCheck(env);
}

static int response(JNIEnv *env, Transport *t, jclass cls, jobject obj) {
    jfieldID field = (*env)->GetFieldID(env, cls, "status", "I");
    if (!field) return -1;
    int status = (*env)->GetIntField(env, obj, field);
    if (status < 0) {
        jfieldID error = (*env)->GetFieldID(env, cls, "error", "Ljava/lang/String;");
        jstring msg = error ? (*env)->GetObjectField(env, obj, error) : NULL;
        const char *s = msg ? (*env)->GetStringUTFChars(env, msg, NULL) : NULL;
        if (s) {
            moi_net_fail(t, s);
            (*env)->ReleaseStringUTFChars(env, msg, s);
        }
        return -1;
    }
    if (!strcmp(t->method, "WEBSOCKET")) {
        if (status == 101) {
            t->state = (*env)->NewGlobalRef(env, obj);
            return t->state ? status : -1;
        }
        free(t->output);
        t->output = NULL;
    } else if (!copy_result(env, obj, cls, "headers", &t->headers, &t->header_size)) return -1;
    if (!copy_result(env, obj, cls, "data", &t->output, &t->size)) return -1;
    return status;
}

int moi_net_execute(Transport *t) {
    JNIEnv *env = moi_jni_begin(24);
    if (!env) return moi_net_fail(t, "no JNI environment");
    int status = moi_net_fail(t, "network client unavailable");
    jclass cls = moi_jni_class(env, SDL_GetAndroidActivity(), "org.moi.scheme.Network");
    if (!cls) goto done;
    jmethodID init = (*env)->GetMethodID(env, cls, "<init>",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;[BII)V");
    if (!init) goto done;
    jstring method = (*env)->NewStringUTF(env, t->method);
    jstring url = method ? (*env)->NewStringUTF(env, t->url) : NULL;
    jstring fields = url ? (*env)->NewStringUTF(env, t->fields) : NULL;
    jbyteArray input = fields ? moi_jni_bytes(env, t->input, t->length) : NULL;
    if (!input) goto done;
    jobject obj = (*env)->NewObject(env, cls, init, method, url, fields, input, t->timeout, t->limit);
    if (obj && !(*env)->ExceptionCheck(env)) status = response(env, t, cls, obj);
done:
    return moi_jni_end(env) ? status : -1;
}

int moi_net_send(Transport *t, int text) {
    JNIEnv *env = moi_jni_begin(8);
    if (!env) return moi_net_fail(t, "no JNI environment");
    jobject socket = t->state;
    jmethodID send = moi_jni_method(env, socket, "send", "([BZ)Z");
    jbyteArray input = send ? moi_jni_bytes(env, t->input, t->length) : NULL;
    int ok = input && (*env)->CallBooleanMethod(env, socket, send, input, text ? JNI_TRUE : JNI_FALSE);
    return moi_jni_end(env) && ok ? 0 : moi_net_fail(t, "WebSocket send failed");
}

int moi_net_receive(Transport *t) {
    JNIEnv *env = moi_jni_begin(8);
    if (!env) return moi_net_fail(t, "no JNI environment");
    jobject socket = t->state;
    jclass cls = socket ? (*env)->GetObjectClass(env, socket) : NULL;
    jmethodID receive = cls ? (*env)->GetMethodID(env, cls, "receive", "()V") : NULL;
    int status = moi_net_fail(t, "WebSocket receive failed");
    if (receive) (*env)->CallVoidMethod(env, socket, receive);
    if (!(*env)->ExceptionCheck(env) && receive) status = response(env, t, cls, socket);
    return moi_jni_end(env) ? status : -1;
}

void moi_net_close(Transport *t) {
    jobject socket = t->state;
    if (!socket) return;
    JNIEnv *env = moi_jni_begin(2);
    if (env) {
        jmethodID close = moi_jni_method(env, socket, "close", "()V");
        if (close) (*env)->CallVoidMethod(env, socket, close);
        moi_jni_end(env);
    } else env = SDL_GetAndroidJNIEnv();
    if (env) (*env)->DeleteGlobalRef(env, socket);
    t->state = NULL;
}
