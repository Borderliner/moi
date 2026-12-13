// Optional LibVLC 3 backend for selected files. Bundled assets continue to
// use the system player. Only the SDL thread calls the player API.
#include "playback.h"
#include <scheme.h>

typedef struct track {
    int id;
    char *name;
    struct track *next;
} track;
typedef void *(*lock_fn)(void *, void **);
typedef void (*show_fn)(void *, void *);
typedef void (*unlock_fn)(void *, void *, void *const *);
typedef unsigned (*format_fn)(void **, char *, unsigned *, unsigned *, unsigned *, unsigned *);
typedef void (*cleanup_fn)(void *);
typedef int (*open_fn)(void *, void **, uint64_t *);
typedef int64_t (*read_fn)(void *, unsigned char *, size_t);
typedef int (*seek_fn)(void *, uint64_t);
typedef void (*close_fn)(void *);

// Both supported targets use the 64-bit C ABI. Resolve only the stable
// functions we use from the pinned player, never a system VLC installation.
#define VLC_API(X) \
    X(void *, new, (int, const char *const *)) \
    X(void, release, (void *)) \
    X(void *, media_new_callbacks, (void *, open_fn, read_fn, seek_fn, close_fn, void *)) \
    X(void, media_add_option, (void *, const char *)) \
    X(void, media_release, (void *)) \
    X(void *, media_player_new_from_media, (void *)) \
    X(void, media_player_release, (void *)) \
    X(int, media_player_get_state, (void *)) \
    X(int, media_player_play, (void *)) \
    X(void, media_player_stop, (void *)) \
    X(void, media_player_set_pause, (void *, int)) \
    X(int64_t, media_player_get_time, (void *)) \
    X(int64_t, media_player_get_length, (void *)) \
    X(void, media_player_set_time, (void *, int64_t)) \
    X(int, media_player_set_rate, (void *, float)) \
    X(int, media_player_add_slave, (void *, int, const char *, bool)) \
    X(int, audio_set_volume, (void *, int)) \
    X(int, audio_get_track, (void *)) \
    X(int, audio_set_track, (void *, int)) \
    X(track *, audio_get_track_description, (void *)) \
    X(int, video_get_spu, (void *)) \
    X(int, video_set_spu, (void *, int)) \
    X(track *, video_get_spu_description, (void *)) \
    X(void, track_description_list_release, (track *)) \
    X(int, video_get_size, (void *, unsigned, unsigned *, unsigned *)) \
    X(void, video_set_callbacks, (void *, lock_fn, unlock_fn, show_fn, void *)) \
    X(void, video_set_format_callbacks, (void *, format_fn, cleanup_fn))

#define DECLARE(result, name, args) static result (*vlc_##name) args;
VLC_API(DECLARE)
static SDL_SharedObject *library;
static void *engine, *player;
static char *filename;
static SDL_Mutex *mutex;
static SDL_Texture *texture;
static bool dirty, failed;
static unsigned width, height, pitch;
static void *pixels;

static bool initialize(void) {
    if (engine) return true;
    if (!library) {
#ifdef _WIN32
        char *path = NULL;
        SDL_asprintf(&path, "%slibvlc.dll", SDL_GetBasePath());
        if (!path) return false;
        library = SDL_LoadObject(path);
        SDL_free(path);
#else
        extern bool moi_load_cinema(void);
        if (!moi_load_cinema()) return false;
        library = SDL_LoadObject("libvlc.so");
#endif
        if (!library) {
            SDL_Log("moi: cannot load cinema runtime: %s", SDL_GetError());
            return false;
        }
#define RESOLVE(result, name, args) \
        vlc_##name = (result (*) args)SDL_LoadFunction(library, "libvlc_" #name); \
        if (!vlc_##name) { SDL_UnloadObject(library); library = NULL; return false; }
        VLC_API(RESOLVE)
    }
    const char *args[] = {
        "--ignore-config", "--no-video-title-show", "--no-sub-autodetect-file",
#ifdef __ANDROID__
        "--aout=opensles",
#endif
    };
    if (!mutex) mutex = SDL_CreateMutex();
    if (mutex) engine = vlc_new(SDL_arraysize(args), args);
    return engine != NULL;
}

// Use SDL for both UTF-8 paths and scoped Android document URIs. LibVLC
// never interprets user-provided filenames as options or network URLs.
static int open_stream(void *name, void **out, uint64_t *size) {
    SDL_IOStream *file = SDL_IOFromFile(name, "rb");
    if (!file) return -1;
    *out = file;
    *size = (uint64_t)SDL_GetIOSize(file);
    return 0;
}
static int64_t read_stream(void *file, unsigned char *data, size_t n) {
    size_t read = SDL_ReadIO(file, data, n);
    return read || SDL_GetIOStatus(file) != SDL_IO_STATUS_ERROR ? (int64_t)read : -1;
}
static int seek_stream(void *file, uint64_t offset) {
    return SDL_SeekIO(file, (int64_t)offset, SDL_IO_SEEK_SET) < 0 ? -1 : 0;
}
static void close_stream(void *file) { SDL_CloseIO(file); }

// Allocate per decoder format. The display callback publishes a completed
// frame and recycles the old one. GPU objects stay on the SDL thread.
struct frame { void *data; unsigned w, h, stride; };
static unsigned setup(void **opaque, char *format, unsigned *w, unsigned *h,
                      unsigned *pitches, unsigned *lines) {
    if (!*w || !*h) return 0;
    double scale = SDL_min(1.0, SDL_min(1920.0 / *w, 1080.0 / *h));
    *w = SDL_max(1, (unsigned)(*w * scale));
    *h = SDL_max(1, (unsigned)(*h * scale));
    *pitches = (*w * 4 + 31) & ~31u;
    *lines = (*h + 31) & ~31u;
    SDL_memcpy(format, "RV32", 4);
    struct frame *f = SDL_calloc(1, sizeof(*f));
    if (!f) return 0;
    f->w = *w; f->h = *h; f->stride = *pitches;
    f->data = SDL_aligned_alloc(32, *pitches * *lines);
    if (!f->data) { SDL_free(f); return 0; }
    *opaque = f;
    return 1;
}
static void *lock_frame(void *opaque, void **planes) {
    struct frame *f = opaque;
    *planes = f->data;
    return f;
}
static void show_frame(void *opaque, void *picture) {
    struct frame *f = picture;
    SDL_LockMutex(mutex);
    if (!pixels || width != f->w || height != f->h) {
        SDL_aligned_free(pixels);
        pixels = SDL_aligned_alloc(32, f->stride * ((f->h + 31) & ~31u));
    }
    if (pixels) {
        void *old = pixels;
        pixels = f->data; f->data = old;
        width = f->w; height = f->h; pitch = f->stride; dirty = true;
    }
    SDL_UnlockMutex(mutex);
}
static void cleanup(void *opaque) {
    struct frame *f = opaque;
    SDL_aligned_free(f->data);
    SDL_free(f);
}
void moi_cinema_reset(void) {
    if (texture) SDL_DestroyTexture(texture);
    texture = NULL;
}
int moi_cinema_display(SDL_Renderer *renderer, const SDL_FRect *rect) {
    if (!player || rect->w <= 0 || rect->h <= 0) return 0;
    SDL_LockMutex(mutex);
    if (pixels && (dirty || !texture)) {
        if (texture && (texture->w != width || texture->h != height)) moi_cinema_reset();
        if (!texture) texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_XRGB8888,
                                                SDL_TEXTUREACCESS_STREAMING, width, height);
        if (texture) dirty = !SDL_UpdateTexture(texture, NULL, pixels, pitch);
    }
    SDL_UnlockMutex(mutex);
#ifdef _WIN32
    if (texture) SDL_SetTextureColorModFloat(texture, moi_player_gain, moi_player_gain, moi_player_gain);
#endif
    return texture && SDL_RenderTexture(renderer, texture, NULL, rect);
}
static void stop(void) {
    if (player) {
        vlc_media_player_stop(player);
        vlc_media_player_release(player);
        player = NULL;
    }
    moi_cinema_reset();
    SDL_aligned_free(pixels); pixels = NULL;
    SDL_free(filename); filename = NULL;
    width = height = 0;
    failed = false;
}
void moi_cinema_close(void) {
    stop();
    if (engine) { vlc_release(engine); engine = NULL; }
    if (mutex) { SDL_DestroyMutex(mutex); mutex = NULL; }
}
static bool load(const char *path) {
#ifdef _WIN32
    if (SDL_strncmp(path, "\\\\", 2) &&
        (!SDL_isalpha(path[0]) || path[1] != ':' || (path[2] != '\\' && path[2] != '/'))) return false;
#else
    if (*path != '/' && SDL_strncmp(path, "content://", 10)) return false;
#endif
    if (!initialize()) return false;
    filename = SDL_strdup(path);
    if (!filename) return false;
    void *media = vlc_media_new_callbacks(engine, open_stream, read_stream, seek_stream, close_stream, filename);
    if (!media) return false;
    vlc_media_add_option(media, ":start-paused");
    player = vlc_media_player_new_from_media(media);
    vlc_media_release(media);
    if (!player) return false;
    vlc_video_set_callbacks(player, lock_frame, NULL, show_frame, NULL);
    vlc_video_set_format_callbacks(player, setup, cleanup);
    return vlc_media_player_play(player) == 0;
}

static int state(void) {
    if (failed) return FAILED_MEDIA;
    if (!player) return EMPTY;
    switch (vlc_media_player_get_state(player)) {
    case 3: return PLAYING;
    case 4: return PAUSED;
    case 5: case 6: return ENDED;
    case 7: return FAILED_MEDIA;
    default: return LOADING;
    }
}

double moi_cinema_command(int op, const char *path, double value) {
    if (op == STOP) { stop(); return 1; }
    if (op == LOAD) { failed = !load(path); return !failed; }
    if (op == STATE) return state();
    if (!player) return 0;
    switch (op) {
    case PLAY:
        if (state() == ENDED) { vlc_media_player_stop(player); return vlc_media_player_play(player) == 0; }
        vlc_media_player_set_pause(player, 0); break;
    case PAUSE: vlc_media_player_set_pause(player, 1); break;
    case SEEK: vlc_media_player_set_time(player, (int64_t)(1000 * value)); break;
    case VOLUME: return !vlc_audio_set_volume(player, (int)SDL_round(value * 100));
    case RATE: return !vlc_media_player_set_rate(player, (float)value);
    case POSITION: return vlc_media_player_get_time(player) / 1000.0;
    case DURATION: return vlc_media_player_get_length(player) / 1000.0;
    case WIDTH: case HEIGHT: {
        unsigned w = 0, h = 0;
        if (vlc_video_get_size(player, 0, &w, &h)) {
            SDL_LockMutex(mutex);
            w = width; h = height;
            SDL_UnlockMutex(mutex);
        }
        return op == WIDTH ? w : h;
    }
    case 13: return vlc_audio_get_track(player);
    case 14: return vlc_video_get_spu(player);
    case 15: return !vlc_audio_set_track(player, (int)value);
    case 16: return !vlc_video_set_spu(player, (int)value);
    case 17: return !SDL_strncmp(path, "file:///", 8) &&
                    !vlc_media_player_add_slave(player, 0, path, true);
    default: return 0;
    }
    return 1;
}

static const char *track_info(int audio, int index, int *id) {
    static char name[1024];
    if (!player || index < 0) return NULL;
    track *list = audio ? vlc_audio_get_track_description(player) : vlc_video_get_spu_description(player);
    track *item = list;
    while (item && index-- > 0) item = item->next;
    if (item) {
        *id = item->id;
        SDL_utf8strlcpy(name, item->name ? item->name : "", sizeof(name));
    }
    bool found = item != NULL;
    if (list) vlc_track_description_list_release(list);
    return found ? name : NULL;
}
// The Scheme caller owns both buffers for the duration of a worker job.
static int document(int mode, const char *path, Uint8 *data, int capacity) {
    if (!path || !data || capacity < 1 || capacity > 4 * 1024 * 1024) return -1;
    SDL_IOStream *file = SDL_IOFromFile(path, mode == 1 ? "wb" : "rb");
    if (!file) return -1;
    int result = -1;
    if (mode == 1) {
        if (SDL_WriteIO(file, data, capacity) == capacity) result = capacity;
    } else if (mode == 2 && capacity == 16) {
        // OpenSubtitles hash, including the full 64-bit length for large MKVs.
        Sint64 size = SDL_GetIOSize(file);
        Uint64 sum = (Uint64)size;
        Uint64 block[8192];
        for (int i = 0; i < 2; i++) {
            if (size < 131072 || (i && SDL_SeekIO(file, size - 65536, SDL_IO_SEEK_SET) < 0) ||
                SDL_ReadIO(file, block, sizeof(block)) != sizeof(block)) goto done;
            for (int j = 0; j < 8192; j++) sum += SDL_Swap64LE(block[j]);
        }
        char hash[17];
        SDL_snprintf(hash, sizeof(hash), "%016" SDL_PRIx64, sum);
        SDL_memcpy(data, hash, 16);
        result = 16;
    } else if (mode == 0) {
        int n = (int)SDL_ReadIO(file, data, capacity);
        Uint8 more;
        if (!SDL_ReadIO(file, &more, 1) && SDL_GetIOStatus(file) == SDL_IO_STATUS_EOF) result = n;
    }
done:
    return SDL_CloseIO(file) ? result : -1;
}

void moi_cinema_register(void) {
    Sforeign_symbol("moi_cinema_document", (void *)document);
#ifdef __ANDROID__
    extern int moi_cinema_resolve(void *, int, int);
    Sforeign_symbol("moi_cinema_resolve", (void *)moi_cinema_resolve);
#endif
    Sforeign_symbol("moi_cinema_track", (void *)track_info);
}
