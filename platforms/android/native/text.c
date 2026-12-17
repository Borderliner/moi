#include "text/text.h"
#include <jni.h>

// NewStringUTF uses modified UTF-8. Decode real UTF-8 first, including
// supplementary characters, then pass UTF-16 code units to the JVM.
static jstring string(JNIEnv *env, const char *utf8) {
    // UTF-8 and JNI modified UTF-8 agree up to the first supplementary
    // character in a NUL-terminated string. Avoid iconv on common labels.
    const unsigned char *p = (const unsigned char *)utf8;
    while (*p && *p < 0xf0) ++p;
    if (!*p) return (*env)->NewStringUTF(env, utf8);
    jchar *wide = (jchar *)SDL_iconv_string("UTF-16LE", "UTF-8", utf8, SDL_strlen(utf8) + 1);
    if (!wide) return NULL;
    int count = 0;
    while (wide[count]) ++count;
    jstring result = (*env)->NewString(env, wide, count);
    SDL_free(wide);
    return result;
}

static bool shape(const char *text, const char *font, int pixels, int weight, int foreground,
                  SDL_Surface **result, double *out) {
    SDL_Surface *surface = NULL;
    bool ok = false;
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 10) < 0) {
        if (env) (*env)->ExceptionClear(env);
        SDL_SetError("Cannot initialize Android text rendering");
        return false;
    }
    jobject app = SDL_GetAndroidActivity();
    jclass cls = app ? (*env)->GetObjectClass(env, app) : NULL;
    jmethodID render = cls ? (*env)->GetMethodID(env, cls, "renderText",
        "(Ljava/lang/String;Ljava/lang/String;IIIZ)[I") : NULL;
    jstring label = render ? string(env, text) : NULL;
    jstring path = label ? string(env, font) : NULL;
    jintArray data = path ? (*env)->CallObjectMethod(env, app, render, label, path, pixels, weight, foreground,
                                                      out ? JNI_TRUE : JNI_FALSE) : NULL;
    if (!(*env)->ExceptionCheck(env) && data && (*env)->GetArrayLength(env, data) >= 2) {
        jint dims[2];
        (*env)->GetIntArrayRegion(env, data, 0, 2, dims);
        int w = dims[0], h = dims[1];
        if (w > 0 && h > 0 && (out || w <= 2097152/h)) {
            if (out) {
                out[0] = w;
                out[1] = h;
                ok = true;
            } else if ((*env)->GetArrayLength(env, data) == w*h + 2) {
                surface = SDL_CreateSurface(w, h, SDL_PIXELFORMAT_ARGB8888);
                if (surface) {
                    (*env)->GetIntArrayRegion(env, data, 2, w*h, (jint *)surface->pixels);
                    ok = true;
                }
            }
        }
    }
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_DestroySurface(surface);
        ok = false;
    }
    (*env)->PopLocalFrame(env, NULL);
    if (!ok) return SDL_SetError("Cannot render Android text, check font file and label size");
    if (result) *result = surface;
    return true;
}

bool moi_measure_text(const char *text, const char *font, int pixels, int weight, double *out) {
    return shape(text, font, pixels, weight, 0xffffff, NULL, out);
}

SDL_Surface *moi_render_text(const char *text, const char *font, int pixels, int weight, int foreground) {
    SDL_Surface *surface = NULL;
    shape(text, font, pixels, weight, foreground, &surface, NULL);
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
