#include <scheme.h>
#include "runtime/documents.h"
#include "runtime/windows.h"
#ifdef __ANDROID__
#include <jni.h>
#endif

// Kept in sync with (moi documents) and the Android SAF adapter. Inputs
// and replies are owned outside Chez during blocking calls.
enum {
    OPEN_ONE = 1, OPEN_MANY, SAVE_ONE, PICK_FOLDER, SELECTION, DISPLAY_NAME,
    READ_DOCUMENT, WRITE_DOCUMENT, RETAIN, PERSISTED, RELEASE_GRANT, CHILDREN, DIRECTORY
};
enum { MAX_LIST = 4 * 1024 * 1024, MAX_BYTES = 64 * 1024 * 1024 };
typedef struct {
    int length;
    unsigned char bytes[];
} Reply;

static Reply *allocate(int length) {
    if (length < 0 || length > MAX_BYTES) return NULL;
    Reply *r = SDL_malloc(sizeof(*r) + length);
    if (r) r->length = length;
    return r;
}
static Reply *answer(const char *text) {
    if (!text) return NULL;
    Reply *r = allocate((int)SDL_strlen(text));
    if (r) SDL_memcpy(r->bytes, text, r->length);
    return r;
}
static int moi_document_length(Reply *r) { return r->length; }
static void moi_document_take(Reply *r, void *dest) {
    if (dest && r->length) SDL_memcpy(dest, r->bytes, r->length);
    SDL_free(r);
}

#ifndef __ANDROID__
// The callback can run before SDL_Show* returns or on a different thread.
// Keep the filter and suggested filename alive until it has completed.
typedef struct {
    char *value;
    SDL_DialogFileFilter filters[2];
    bool folder;
} Dialog;
static SDL_SpinLock lock;
static Dialog *pending;
static Reply *completed;

static Reply *selected_files(const char *const *files, bool folder) {
    if (!files) return answer("E");
    if (!*files) return answer("C");
    size_t length = 0;
    for (int i = 0; files[i]; ++i) {
        size_t n = SDL_strlen(files[i]);
        if (!n || n + 2 > MAX_LIST - length) return answer("E");
        length += n + 2;
    }
    Reply *r = allocate((int)length);
    if (!r) return NULL;
    unsigned char *p = r->bytes;
    for (int i = 0; files[i]; ++i) {
        size_t n = SDL_strlen(files[i]) + 1;
        *p++ = folder ? 'D' : 'F';
        SDL_memcpy(p, files[i], n);
        p += n;
    }
    return r;
}
static void SDLCALL chosen(void *context, const char *const *files, int filter) {
    (void)filter;
    Dialog *d = context;
    Reply *r = selected_files(files, d->folder);
    SDL_LockSpinlock(&lock);
    if (pending == d) {
        pending = NULL;
        completed = r;
        r = NULL;
    }
    SDL_UnlockSpinlock(&lock);
    SDL_free(r);
    SDL_free(d->value);
    SDL_free(d);
}
static Reply *dialog(int op, const char *value) {
    if (op == SELECTION) {
        SDL_LockSpinlock(&lock);
        Reply *r = completed;
        completed = NULL;
        SDL_UnlockSpinlock(&lock);
        return r;
    }
    Dialog *d = SDL_calloc(1, sizeof(*d));
    if (!d || !(d->value = SDL_strdup(value))) { SDL_free(d); return NULL; }
    d->folder = op == PICK_FOLDER;
    SDL_LockSpinlock(&lock);
    bool busy = pending || completed;
    if (!busy) pending = d;
    SDL_UnlockSpinlock(&lock);
    if (busy) {
        SDL_free(d->value);
        SDL_free(d);
        return NULL;
    }
    SDL_Window *parent = moi_primary_window();
    if (op == PICK_FOLDER) SDL_ShowOpenFolderDialog(chosen, d, parent, NULL, false);
    else if (op == SAVE_ONE) SDL_ShowSaveFileDialog(chosen, d, parent, NULL, 0, d->value);
    else {
        d->filters[0] = (SDL_DialogFileFilter){"Matching files", d->value};
        d->filters[1] = (SDL_DialogFileFilter){"All files", "*"};
        SDL_ShowOpenFileDialog(chosen, d, parent, *value ? d->filters : NULL,
                               *value ? 2 : 0, NULL, op == OPEN_MANY);
    }
    return answer("Y");
}
#else
static Reply *android_request(int op, const char *value, const void *input, int n) {
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env || (*env)->PushLocalFrame(env, 12) < 0) return NULL;
    Reply *r = NULL;
    jobject activity = SDL_GetAndroidActivity();
    jclass cls = activity ? (*env)->GetObjectClass(env, activity) : NULL;
    jmethodID method = cls ? (*env)->GetMethodID(env, cls, "documentRequest", "(I[B[BI)[B") : NULL;
    int len = (int)SDL_strlen(value);
    jbyteArray path = method ? (*env)->NewByteArray(env, len) : NULL;
    jbyteArray data = NULL;
    if (!path) goto done;
    if (len) (*env)->SetByteArrayRegion(env, path, 0, len, (const jbyte *)value);
    if (op == WRITE_DOCUMENT) {
        data = (*env)->NewByteArray(env, n);
        if (!data) goto done;
        if (n) (*env)->SetByteArrayRegion(env, data, 0, n, input);
    }
    jbyteArray result = (*env)->CallObjectMethod(env, activity, method, op, path, data, n);
    if (result && !(*env)->ExceptionCheck(env)) {
        int length = (*env)->GetArrayLength(env, result);
        r = allocate(length);
        if (r && length) (*env)->GetByteArrayRegion(env, result, 0, length, (jbyte *)r->bytes);
    }
done:
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_free(r);
        r = NULL;
    }
    (*env)->PopLocalFrame(env, NULL);
    return r;
}
#endif

static Reply *moi_document_query(int op, const char *value, const void *data, int n) {
    if (!value || n < 0 || n > MAX_BYTES) return NULL;
#ifdef __ANDROID__
    if (op <= SELECTION || op == DIRECTORY || SDL_strncmp(value, "content://", 10) == 0)
        return android_request(op, value, data, n);
#else
    if (op <= SELECTION) return dialog(op, value);
    if (SDL_strncmp(value, "content://", 10) == 0) return NULL;
    if (op == DIRECTORY) {
        static const SDL_Folder folders[] = {
            SDL_FOLDER_HOME, SDL_FOLDER_DESKTOP, SDL_FOLDER_DOCUMENTS, SDL_FOLDER_DOWNLOADS,
            SDL_FOLDER_MUSIC, SDL_FOLDER_PICTURES, SDL_FOLDER_VIDEOS
        };
        return (size_t)n < SDL_arraysize(folders) ? answer(SDL_GetUserFolder(folders[n])) : NULL;
    }
#endif
    if (op != READ_DOCUMENT && op != WRITE_DOCUMENT) return NULL;
    SDL_IOStream *file = SDL_IOFromFile(value, op == READ_DOCUMENT ? "rb" : "wb");
    if (!file) return NULL;
    Reply *result = NULL;
    if (op == READ_DOCUMENT) {
        Sint64 size = SDL_GetIOSize(file);
        if (size >= 0 && size <= n) result = allocate((int)size);
        if (result && size && SDL_ReadIO(file, result->bytes, (size_t)size) != (size_t)size) {
            SDL_free(result);
            result = NULL;
        }
    } else if (!n || SDL_WriteIO(file, data, n) == (size_t)n) result = answer("Y");
    if (!SDL_CloseIO(file)) { SDL_free(result); result = NULL; }
    return result;
}

void moi_documents_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_document_query); BIND(moi_document_length); BIND(moi_document_take);
    Sforeign_symbol("moi_document_copy", (void *)SDL_memcpy);
#undef BIND
}
void moi_documents_shutdown(void) {
#ifndef __ANDROID__
    SDL_LockSpinlock(&lock);
    pending = NULL;  // A late platform callback owns its Dialog.
    Reply *r = completed;
    completed = NULL;
    SDL_UnlockSpinlock(&lock);
    SDL_free(r);
#endif
}
