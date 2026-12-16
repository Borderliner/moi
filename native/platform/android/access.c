#include "accessibility/access.h"
#include <jni.h>

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_controlAction(
    JNIEnv *env, jclass cls, jint id, jboolean activate) {
    (void)env;
    (void)cls;
    return id > 0 && moi_access_action(id, activate != JNI_FALSE);
}

static bool put(JNIEnv *env, jobjectArray array, int i, const char *s) {
    jchar *wide = (jchar *)SDL_iconv_string("UTF-16LE", "UTF-8", s, SDL_strlen(s)+1);
    if (!wide) return false;
    int len = 0;
    while (wide[len]) ++len;
    jstring value = (*env)->NewString(env, wide, len);
    SDL_free(wide);
    if (!value) return false;
    (*env)->SetObjectArrayElement(env, array, i, value);
    (*env)->DeleteLocalRef(env, value);
    return !(*env)->ExceptionCheck(env);
}

void moi_access_publish(SDL_Window *window, const MoiItem *items, int count) {
    (void)window;
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return;
    if ((*env)->PushLocalFrame(env, 10) < 0) { (*env)->ExceptionClear(env); return; }
    jobject app = SDL_GetAndroidActivity();
    jclass cls = app ? (*env)->GetObjectClass(env, app) : NULL;
    jmethodID send = cls ? (*env)->GetMethodID(env, cls, "publishControls", "([I[Ljava/lang/String;)V") : NULL;
    jclass string = send ? (*env)->FindClass(env, "java/lang/String") : NULL;
    jintArray data = string ? (*env)->NewIntArray(env, count*10) : NULL;
    jobjectArray labels = data ? (*env)->NewObjectArray(env, count*2, string, NULL) : NULL;
    if (labels) {
        for (int i = 0; i < count; ++i) {
            const MoiItem *n = items+i;
            SDL_Rect b = n->bounds;
            jint row[10] = {n->id, n->role, n->flags, b.x, b.y, b.x+b.w, b.y+b.h};
            SDL_memcpy(row+7, &n->minimum, sizeof(float));
            SDL_memcpy(row+8, &n->maximum, sizeof(float));
            SDL_memcpy(row+9, &n->current, sizeof(float));
            (*env)->SetIntArrayRegion(env, data, i*10, 10, row);
            if ((*env)->ExceptionCheck(env) || !put(env, labels, 2*i, n->name) ||
                !put(env, labels, 2*i+1, n->value)) goto done;
        }
        (*env)->CallVoidMethod(env, app, send, data, labels);
    }
done:
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: accessibility snapshot unavailable");
    }
    (*env)->PopLocalFrame(env, NULL);
}

void moi_access_close(void) {
    // All Java references belong to the activity.
}
