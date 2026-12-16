#include <SDL3/SDL.h>
#include <jni.h>
#include "modules/network/network.h"

// A native worker has no application class loader for FindClass.
static jclass network_class(JNIEnv *env) {
    jobject activity = SDL_GetAndroidActivity();
    if (!activity) return NULL;
    jclass owner = (*env)->GetObjectClass(env, activity);
    jmethodID getter = (*env)->GetMethodID(env, owner, "getClassLoader", "()Ljava/lang/ClassLoader;");
    jobject loader = getter ? (*env)->CallObjectMethod(env, activity, getter) : NULL;
    if (!loader) return NULL;
    jclass cls = (*env)->GetObjectClass(env, loader);
    jmethodID load = (*env)->GetMethodID(env, cls, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
    jstring name = (*env)->NewStringUTF(env, "org.moi.scheme.Network");
    return load && name ? (*env)->CallObjectMethod(env, loader, load, name) : NULL;
}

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
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 24) < 0) return moi_net_fail(t, "no JNI environment");
    int status = moi_net_fail(t, "network client unavailable");
    jclass cls = network_class(env);
    if (!cls) goto done;
    jmethodID init = (*env)->GetMethodID(env, cls, "<init>",
        "(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;[BII)V");
    if (!init) goto done;
    jstring method = (*env)->NewStringUTF(env, t->method);
    jstring url = (*env)->NewStringUTF(env, t->url);
    jstring fields = (*env)->NewStringUTF(env, t->fields);
    jbyteArray input = (*env)->NewByteArray(env, t->length);
    if (!input || !method || !url || !fields) goto done;
    if (t->length) (*env)->SetByteArrayRegion(env, input, 0, t->length, (const jbyte *)t->input);
    jobject obj = (*env)->NewObject(env, cls, init, method, url, fields, input, t->timeout, t->limit);
    if (obj && !(*env)->ExceptionCheck(env)) status = response(env, t, cls, obj);
done:
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    (*env)->PopLocalFrame(env, NULL);
    return status;
}

int moi_net_send(Transport *t, int text) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 8) < 0) return moi_net_fail(t, "no JNI environment");
    jobject socket = t->state;
    jclass cls = (*env)->GetObjectClass(env, socket);
    jmethodID send = (*env)->GetMethodID(env, cls, "send", "([BZ)Z");
    jbyteArray input = (*env)->NewByteArray(env, t->length);
    if (input && t->length)
        (*env)->SetByteArrayRegion(env, input, 0, t->length, (const jbyte *)t->input);
    int ok = input && send && (*env)->CallBooleanMethod(env, socket, send, input, text ? JNI_TRUE : JNI_FALSE);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        ok = 0;
    }
    (*env)->PopLocalFrame(env, NULL);
    return ok ? 0 : moi_net_fail(t, "WebSocket send failed");
}

int moi_net_receive(Transport *t) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 8) < 0) return moi_net_fail(t, "no JNI environment");
    jobject socket = t->state;
    jclass cls = (*env)->GetObjectClass(env, socket);
    jmethodID receive = (*env)->GetMethodID(env, cls, "receive", "()V");
    int status = moi_net_fail(t, "WebSocket receive failed");
    if (receive) (*env)->CallVoidMethod(env, socket, receive);
    if (!(*env)->ExceptionCheck(env) && receive) status = response(env, t, cls, socket);
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    (*env)->PopLocalFrame(env, NULL);
    return status;
}

void moi_net_close(Transport *t) {
    jobject socket = t->state;
    if (!socket) return;
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    jclass cls = (*env)->GetObjectClass(env, socket);
    jmethodID close = (*env)->GetMethodID(env, cls, "close", "()V");
    if (close) (*env)->CallVoidMethod(env, socket, close);
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
    (*env)->DeleteLocalRef(env, cls);
    (*env)->DeleteGlobalRef(env, socket);
}
