#include "../text.h"
#include <jni.h>

// NewStringUTF uses modified UTF-8. Decode real UTF-8 first, including
// supplementary characters, then pass UTF-16 code units to the JVM.
static jstring string(JNIEnv *env, const char *utf8) {
    jchar *wide = (jchar *)SDL_iconv_string("UTF-16LE", "UTF-8", utf8, SDL_strlen(utf8) + 1);
    if (!wide) return NULL;
    int count = 0;
    while (wide[count]) ++count;
    jstring result = (*env)->NewString(env, wide, count);
    SDL_free(wide);
    return result;
}

SDL_Surface *moi_render_text(const char *text, const char *font, int pixels, int weight) {
    SDL_Surface *surface = NULL;
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 10) < 0) {
        if (env) (*env)->ExceptionClear(env);
        SDL_SetError("Cannot initialize Android text rendering");
        return NULL;
    }
    jobject app = SDL_GetAndroidActivity();
    jclass cls = app ? (*env)->GetObjectClass(env, app) : NULL;
    jmethodID render = cls ? (*env)->GetMethodID(env, cls, "renderText",
        "(Ljava/lang/String;Ljava/lang/String;II)[I") : NULL;
    jstring label = render ? string(env, text) : NULL;
    jstring path = label ? string(env, font) : NULL;
    jintArray data = path ? (*env)->CallObjectMethod(env, app, render, label, path, pixels, weight) : NULL;
    if (!(*env)->ExceptionCheck(env) && data && (*env)->GetArrayLength(env, data) >= 2) {
        jint dims[2];
        (*env)->GetIntArrayRegion(env, data, 0, 2, dims);
        int w = dims[0], h = dims[1];
        if (w > 0 && h > 0 && w <= 2097152/h && (*env)->GetArrayLength(env, data) == w*h + 2) {
            surface = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_ARGB8888);
            if (surface) (*env)->GetIntArrayRegion(env, data, 2, w*h, (jint *)surface->pixels);
        }
    }
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_DestroySurface(surface);
        surface = NULL;
    }
    (*env)->PopLocalFrame(env, NULL);
    if (!surface) SDL_SetError("Cannot render Android text, check font file and label size");
    return surface;
}

bool moi_text_stops(const char *text, const char *font, int pixels, int units, double *out) {
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 10) < 0) {
        if (env) (*env)->ExceptionClear(env);
        return false;
    }
    jobject app = SDL_GetAndroidActivity();
    jclass cls = app ? (*env)->GetObjectClass(env, app) : NULL;
    jmethodID method = cls ? (*env)->GetMethodID(env, cls, "textStops",
        "(Ljava/lang/String;Ljava/lang/String;I)[D") : NULL;
    jstring label = method ? string(env, text) : NULL;
    jstring path = label ? string(env, font) : NULL;
    jdoubleArray data = path ? (*env)->CallObjectMethod(env, app, method, label, path, pixels) : NULL;
    int count = 2*units + 2;
    bool ok = !(*env)->ExceptionCheck(env) && data && (*env)->GetArrayLength(env, data) == count;
    if (ok) (*env)->GetDoubleArrayRegion(env, data, 0, count, out);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        ok = false;
    }
    (*env)->PopLocalFrame(env, NULL);
    return ok;
}
