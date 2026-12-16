#include "modules/images/formats.h"
#include <SDL3_image/SDL_image.h>

enum { MAX_CLIPS = 4, MAX_FRAMES = 256, PIXELS = 2 * 1024 * 1024 };
typedef struct {
    char *path;
    int count, pixels;
    Uint64 last, duration;
    SDL_Surface *frame[MAX_FRAMES];
    Uint64 end[MAX_FRAMES];
} Clip;

static Clip clips[MAX_CLIPS];
static int total;
static Uint64 serial;

static void clear(Clip *clip) {
    SDL_free(clip->path);
    for (int i = 0; i < clip->count; ++i) SDL_DestroySurface(clip->frame[i]);
    total -= clip->pixels;
    SDL_zerop(clip);
}

void moi_formats_clear(void) {
    for (int i = 0; i < MAX_CLIPS; ++i) clear(&clips[i]);
}

static SDL_IOStream *open_asset(const char *path) {
    SDL_IOStream *stream = SDL_IOFromFile(path, "rb");
    if (stream) {
        Sint64 size = SDL_GetIOSize(stream);
        if (size <= 0 || size > 8 * 1024 * 1024) {
            SDL_CloseIO(stream);
            SDL_SetError("Expected an SVG or GIF up to 8 MiB");
            return NULL;
        }
    }
    return stream;
}

SDL_Surface *moi_decode_svg(const char *path, int width, int height) {
    if (width <= 0 || height <= 0 || width > PIXELS / height) {
        SDL_SetError("SVG raster exceeds two megapixels");
        return NULL;
    }
    SDL_IOStream *src = open_asset(path);
    if (!src) return NULL;
    SDL_Surface *surface = IMG_LoadSizedSVG_IO(src, width, height);
    SDL_CloseIO(src);
    return surface;
}

static Clip *oldest(Clip *except) {
    Clip *victim = NULL;
    for (int i = 0; i < MAX_CLIPS; ++i) {
        Clip *c = &clips[i];
        if (c != except && c->count && (!victim || c->last < victim->last)) victim = c;
    }
    return victim;
}

static bool load(Clip *clip, const char *path) {
    SDL_IOStream *src = open_asset(path);
    if (!src) return false;
    Uint8 header[10];
    if (SDL_ReadIO(src, header, sizeof(header)) != sizeof(header) ||
        (SDL_memcmp(header, "GIF89a", 6) && SDL_memcmp(header, "GIF87a", 6)) ||
        SDL_SeekIO(src, 0, SDL_IO_SEEK_SET) != 0) {
        SDL_CloseIO(src);
        return SDL_SetError("Invalid GIF header");
    }
    int w = header[6] + 256 * header[7], h = header[8] + 256 * header[9];
    if (!w || !h || w > PIXELS / h) {
        SDL_CloseIO(src);
        return SDL_SetError("GIF exceeds two megapixels");
    }

    IMG_AnimationDecoder *decoder = IMG_CreateAnimationDecoder_IO(src, true, "gif");
    if (!decoder) return false;
    bool ok = false;
    for (;;) {
        SDL_Surface *frame = NULL;
        Uint64 ms = 0;
        if (!IMG_GetAnimationDecoderFrame(decoder, &frame, &ms)) {
            ok = IMG_GetAnimationDecoderStatus(decoder) == IMG_DECODER_STATUS_COMPLETE && clip->count;
            break;
        }
        if (!frame || frame->w != w || frame->h != h ||
            clip->count >= MAX_FRAMES || clip->pixels + w*h > PIXELS) {
            SDL_DestroySurface(frame);
            SDL_SetError("GIF exceeds 256 frames or two megapixels across all frames");
            break;
        }
        while (total + w*h > PIXELS) clear(oldest(clip));
        total += w*h;
        clip->pixels += w*h;
        clip->duration += ms ? ms : 100;
        clip->end[clip->count] = clip->duration;
        clip->frame[clip->count++] = frame;
    }
    IMG_CloseAnimationDecoder(decoder);
    if (ok) clip->path = SDL_strdup(path);
    if (!clip->path) {
        clear(clip);
        return false;
    }
    return true;
}

SDL_Surface *moi_decode_gif(const char *path, double seconds, bool repeat,
                            int *index, int *count, double *duration) {
    Clip *clip = NULL;
    for (int i = 0; i < MAX_CLIPS; ++i) {
        if (clips[i].path && SDL_strcmp(clips[i].path, path) == 0) {
            clip = &clips[i];
            break;
        }
        if (!clips[i].path) clip = &clips[i];
    }
    if (!clip) {
        clip = oldest(NULL);
        clear(clip);
    }
    if (!clip->path && !load(clip, path)) return NULL;
    clip->last = ++serial;
    double ms = seconds * 1000;
    if (repeat) ms = SDL_fmod(ms, (double)clip->duration);
    int i = 0;
    while (i + 1 < clip->count && ms >= clip->end[i]) ++i;
    *index = i;
    *count = clip->count;
    *duration = clip->duration / 1000.0;
    return clip->frame[i];
}
