#include "rendering/media.h"
#include "rendering/effects.h"
#include "rendering/geometry.h"
#include "text/text.h"
#ifdef MOI_IMAGES
#include "modules/images/formats.h"
#endif
#include <scheme.h>
#ifdef MOI_HAS_spv
#include "image.spv.h"
#endif
#ifdef MOI_HAS_dxil
#include "image.dxil.h"
#endif
#ifdef MOI_HAS_msl
#include "image.msl.h"
#endif

// Dense text needs more entries than a page of images, but shares
// the same pixel budget. Keep speculative measurements independent.
enum { SLOTS = 512, SIZE_SLOTS = 128, MAX_PIXELS = 2 * 1024 * 1024 };
typedef struct Entry {
    struct Entry *older, *newer, *next;
    char *key;
    Uint32 hash;
    SDL_Texture *texture;
    int pixels;
    int foreground; // -1 for images and tintable masks
} Entry;

// Keep speculative measurements (e.g. ellipsis candidates) out of the
// texture budget. Cache pixel dimensions, then apply the current scale.
typedef struct {
    char key[320];
    Uint32 hash;
    double width, height;
} LabelSize;
struct MoiMedia {
    Entry cache[SLOTS];
    Entry *buckets[SLOTS], *oldest, *newest, *free_entries;
    unsigned used;
    LabelSize sizes[SIZE_SLOTS];
    unsigned next_size;
    int total;
    Uint64 uploads;
    SDL_Renderer *renderer;
    SDL_GPUDevice *device;
    SDL_GPUShader *filter;
    SDL_GPURenderState *effects[2];
    bool tried_filter;
    MoiEffects *programs;
};

static MoiMedia primary, *media = &primary;

void moi_media_select(MoiMedia *state) {
    media = state ? state : &primary;
    moi_effects_select(media->programs);
}

MoiMedia *moi_media_create(SDL_Renderer *ren) {
    MoiMedia *state = SDL_calloc(1, sizeof(MoiMedia));
    if (!state || !(state->programs = moi_effects_create())) {
        SDL_free(state);
        return NULL;
    }
    moi_media_select(state);
    moi_media_init(ren);
    moi_media_select(NULL);
    return state;
}

static Uint64 moi_texture_uploads(void) { return media->uploads; }

#ifdef MOI_RENDER_BENCHMARK
// Only the synthetic renderer probe pays for timestamps and counters.
enum { TEXT_HIT, TEXT_MISS, SIZE_HIT, SIZE_MISS, SLOT_EVICT, PIXEL_EVICT,
       RASTER_NS, HIGH_PIXELS, STAT_COUNT };
static Uint64 stats[STAT_COUNT];
static Uint64 moi_cache_stat(int index) {
    return index >= 0 && index < STAT_COUNT ? stats[index] : 0;
}
#define COUNT(field) (++stats[field])
#else
#define COUNT(field) ((void)0)
#endif

static void unlink_age(Entry *e) {
    if (e->newer) e->newer->older = e->older;
    else media->newest = e->older;
    if (e->older) e->older->newer = e->newer;
    else media->oldest = e->newer;
}

static void newest(Entry *e) {
    e->older = media->newest;
    e->newer = NULL;
    if (e->older) e->older->newer = e;
    else media->oldest = e;
    media->newest = e;
}

static void release(Entry *entry) {
    Entry **slot = &media->buckets[entry->hash % SLOTS];
    while (*slot != entry) slot = &(*slot)->next;
    *slot = entry->next;
    unlink_age(entry);
    SDL_DestroyTexture(entry->texture);
    SDL_free(entry->key);
    media->total -= entry->pixels;
    SDL_zerop(entry);
    entry->next = media->free_entries;
    media->free_entries = entry;
}

#ifdef MOI_PLUGINS
#include "plugins/plugin_manager.h"
#endif
static void clear_renderer(void) {
    moi_effects_clear();
    while (media->oldest) release(media->oldest);
    SDL_memset(media->sizes, 0, sizeof(media->sizes));
    for (int i = 0; i < 2; ++i) {
        if (media->effects[i]) SDL_DestroyGPURenderState(media->effects[i]);
        media->effects[i] = NULL;
    }
    if (media->filter) SDL_ReleaseGPUShader(media->device, media->filter);
    media->filter = NULL;
    media->tried_filter = false;
}

void moi_media_destroy(MoiMedia *state) {
    moi_media_select(state);
    clear_renderer();
    moi_media_select(NULL);
    SDL_free(state->programs);
    SDL_free(state);
}

void moi_media_clear(void) {
#ifdef MOI_PLUGINS
    moi_plugins_reset();
#endif
#ifndef __ANDROID__
    moi_text_clear();
#endif
#ifdef MOI_IMAGES
    moi_formats_clear();
#endif
    clear_renderer();
}

static Entry *find_texture(const char *key, int foreground) {
    Uint32 hash = SDL_murmur3_32(key, SDL_strlen(key), 0);
    for (Entry *e = media->buckets[hash % SLOTS]; e; e = e->next) {
        if (e->hash == hash && (foreground < 0 || e->foreground < 0 || e->foreground == foreground) &&
            SDL_strcmp(e->key, key) == 0) {
            if (e != media->newest) {
                unlink_age(e);
                newest(e);
            }
            return e;
        }
    }
    return NULL;
}

SDL_Texture *moi_texture_find(const char *key) {
    Entry *entry = find_texture(key, -1);
    return entry ? entry->texture : NULL;
}

static SDL_Texture *put_texture(const char *key, SDL_Surface *surface, int foreground) {
    if (!surface) return NULL;
    if (surface->h <= 0 || surface->w > MAX_PIXELS / surface->h) {
        SDL_DestroySurface(surface);
        SDL_SetError("Canvas resource exceeds 2 megapixels");
        return NULL;
    }
    int pixels = surface->w * surface->h;
    while (media->total + pixels > MAX_PIXELS) {
        COUNT(PIXEL_EVICT);
        release(media->oldest);
    }
    if (!media->free_entries && media->used == SLOTS) {
        COUNT(SLOT_EVICT);
        release(media->oldest);
    }
    SDL_Texture *texture = SDL_CreateTextureFromSurface(media->renderer, surface);
    SDL_DestroySurface(surface);
    if (!texture) return NULL;
    char *copy = SDL_strdup(key);
    if (!copy) {
        SDL_DestroyTexture(texture);
        return NULL;
    }
    Entry *entry = media->free_entries;
    if (entry) media->free_entries = entry->next;
    else entry = &media->cache[media->used++];
    entry->key = copy;
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);
    entry->hash = SDL_murmur3_32(key, SDL_strlen(key), 0);
    entry->texture = texture;
    entry->next = media->buckets[entry->hash % SLOTS];
    media->buckets[entry->hash % SLOTS] = entry;
    newest(entry);
    entry->pixels = pixels;
    entry->foreground = foreground;
    media->total += pixels;
#ifdef MOI_RENDER_BENCHMARK
    stats[HIGH_PIXELS] = SDL_max(stats[HIGH_PIXELS], (Uint64)media->total);
#endif
    ++media->uploads;
    return texture;
}

SDL_Texture *moi_texture_put(const char *key, SDL_Surface *surface) {
    return put_texture(key, surface, -1);
}

SDL_Texture *moi_white_texture(void) {
    SDL_Texture *texture = moi_texture_find(":white");
    if (texture) return texture;
    SDL_Surface *surface = SDL_CreateSurface(2, 2, SDL_PIXELFORMAT_RGBA32);
    if (!surface) return NULL;
    if (!SDL_FillSurfaceRect(surface, NULL, 0xffffffffu)) {
        SDL_DestroySurface(surface);
        return NULL;
    }
    return moi_texture_put(":white", surface);
}

char *moi_asset_path(const char *name) {
    char *path = NULL;
#ifndef __ANDROID__
    const char *root = SDL_GetBasePath();
    if (!root) return NULL;
#else
    const char *root = "";
#endif
    if (SDL_asprintf(&path, "%scontent/%s", root, name) < 0) return NULL;
    return path;
}

static int moi_asset(const char *name, void *data, int capacity) {
    char *path = moi_asset_path(name);
    if (!path) return -1;
    SDL_IOStream *file = SDL_IOFromFile(path, "rb");
    SDL_free(path);
    if (!file) return -1;
    Sint64 n = SDL_GetIOSize(file);
    if (n > 32*1024*1024) {
        SDL_SetError("Asset exceeds 32 MiB");
        n = -1;
    }
    if (capacity >= 0 && (n != capacity || SDL_ReadIO(file, data, capacity) != (size_t)capacity)) {
        SDL_SetError("Could not read complete asset");
        n = -1;
    }
    SDL_CloseIO(file);
    return (int)n;
}

static SDL_Texture *image(const char *name) {
    SDL_Texture *texture = moi_texture_find(name);
    if (texture) return texture;
    char *path = moi_asset_path(name);
    if (!path) return NULL;
    texture = moi_texture_put(name, SDL_LoadPNG(path));
    SDL_free(path);
    return texture;
}

static int moi_image_size(const char *name, double *out) {
    SDL_Texture *texture = image(name);
    if (!texture) return 0;
    out[0] = texture->w;
    out[1] = texture->h;
    return 1;
}

static int moi_image(const MoiPaint *p, const char *name, const double *box) {
    SDL_Texture *texture = image(name);
    return texture && moi_blit(p, texture, (float)box[0], (float)box[1],
                              (float)box[2], (float)box[3], 0xffffff);
}

static int moi_shader_image(const MoiPaint *p, const char *name, const double *box,
                            const char *shader, const double *uniforms) {
    if (!moi_custom_bind(shader, uniforms)) return moi_image(p, name, box);
    int ok = moi_image(p, name, box);
    return moi_program_end() && ok ? 2 : 0;
}

static int moi_region(const MoiPaint *p, const char *name, const double *src, const double *dst, int tint) {
    SDL_Texture *tex = image(name);
    if (!tex) return 0;
    if (src[0] < 0 || src[1] < 0 || src[2] <= 0 || src[3] <= 0 ||
        src[0] + src[2] > tex->w + 1e-6 || src[1] + src[3] > tex->h + 1e-6)
        return SDL_SetError("Image source rectangle exceeds PNG bounds");
    return moi_blit_region(p, tex, (float)dst[0], (float)dst[1], (float)dst[2], (float)dst[3], tint,
                           (float)(src[0]/tex->w), (float)(src[1]/tex->h),
                           (float)((src[0]+src[2])/tex->w), (float)((src[1]+src[3])/tex->h));
}

static SDL_Surface *rgba_image(const char *name) {
    char *path = moi_asset_path(name);
    SDL_Surface *src = path ? SDL_LoadPNG(path) : NULL;
    SDL_free(path);
    if (!src) return NULL;
    if (src->h <= 0 || src->w > MAX_PIXELS / src->h) {
        SDL_DestroySurface(src);
        SDL_SetError("Canvas resource exceeds two megapixels");
        return NULL;
    }
    SDL_Surface *out = SDL_ConvertSurface(src, SDL_PIXELFORMAT_RGBA32);
    SDL_DestroySurface(src);
    return out;
}

static SDL_Texture *masked_texture(const char *key, SDL_Surface *dest, const char *mask, int luma) {
    SDL_Texture *texture = NULL;
    SDL_Surface *matte = dest ? rgba_image(mask) : NULL;
    if (matte && (dest->w != matte->w || dest->h != matte->h)) {
        SDL_SetError("Image and mask must have identical dimensions");
    } else if (matte) {
        for (int y = 0; y < dest->h; ++y) {
            Uint8 *d = (Uint8 *)dest->pixels + y*dest->pitch;
            const Uint8 *m = (Uint8 *)matte->pixels + y*matte->pitch;
            for (int x = 0; x < dest->w; ++x, d += 4, m += 4) {
                int a = m[3];
                if (luma) a = (a*(2126*m[0] + 7152*m[1] + 722*m[2]) + 1275000)/2550000;
                d[3] = (Uint8)((d[3]*a + 127)/255);
            }
        }
        texture = moi_texture_put(key, dest);
        dest = NULL;
    }
    SDL_DestroySurface(matte);
    SDL_DestroySurface(dest);
    return texture;
}

static int moi_masked(const MoiPaint *p, const char *name, const char *mask, const double *box, int luma) {
    char *key = NULL;
    if (SDL_asprintf(&key, ":mask%d:%s:%s", luma, name, mask) < 0) return 0;
    SDL_Texture *texture = moi_texture_find(key);
    if (!texture) texture = masked_texture(key, rgba_image(name), mask, luma);
    SDL_free(key);
    return texture && moi_blit(p, texture, (float)box[0], (float)box[1],
                              (float)box[2], (float)box[3], 0xffffff);
}

// Copy pixels only on a cache miss. The Scheme bitmap can then move or be
// collected independently of the texture, and can restore it after device loss.
static int moi_bitmap(const char *key, void *pixels, int width, int height, const char *mask, int luma) {
    if (moi_texture_find(key)) return 1;
    SDL_Surface *src = SDL_CreateSurfaceFrom(width, height, SDL_PIXELFORMAT_RGBA32, pixels, width * 4);
    if (!src) return 0;
    if (!*mask) return moi_texture_put(key, src) != NULL;
    SDL_Surface *dest = SDL_DuplicateSurface(src);
    SDL_DestroySurface(src);
    return dest && masked_texture(key, dest, mask, luma) != NULL;
}

static int moi_svg(const MoiPaint *p, const char *name, const double *box, int tint) {
#ifdef MOI_IMAGES
    if (box[2] <= 0 || box[3] <= 0) return 1;
    float sx, sy;
    if (!SDL_GetRenderScale(media->renderer, &sx, &sy)) return 0;
    double w = SDL_ceil(box[2] * SDL_sqrt(p->a*p->a*sx*sx + p->b*p->b*sy*sy));
    double h = SDL_ceil(box[3] * SDL_sqrt(p->c*p->c*sx*sx + p->d*p->d*sy*sy));
    if (w <= 0 || h <= 0) return 1;
    if (w > MAX_PIXELS / h) return SDL_SetError("SVG raster exceeds two megapixels");
    char *key = NULL;
    if (SDL_asprintf(&key, ":svg:%dx%d:%s", (int)w, (int)h, name) < 0) return 0;
    SDL_Texture *texture = moi_texture_find(key);
    if (!texture) {
        char *path = moi_asset_path(name);
        texture = path ? moi_texture_put(key, moi_decode_svg(path, (int)w, (int)h)) : NULL;
        SDL_free(path);
    }
    SDL_free(key);
    if (!texture) return 0;
    double scale = SDL_min(box[2] / texture->w, box[3] / texture->h);
    double width = texture->w * scale, height = texture->h * scale;
    double x = box[0] + (box[2]-width)/2, y = box[1] + (box[3]-height)/2;
    // A native-sized vector mask is already antialiased. Avoid filtering it
    // again between pixels after a fractional layout translation.
    if (p->a == 1 && p->d == 1 && p->b == 0 && p->c == 0 && sx > 0 && sy > 0 &&
        SDL_fabs(width * sx - texture->w) < 0.001 && SDL_fabs(height * sy - texture->h) < 0.001) {
        x = SDL_round((x + p->tx) * sx) / sx - p->tx;
        y = SDL_round((y + p->ty) * sy) / sy - p->ty;
    }
    return moi_blit(p, texture, (float)x, (float)y, (float)width, (float)height, tint);
#else
    return SDL_SetError("Add an SVG asset to the project and rebuild");
#endif
}

static int moi_gif(const MoiPaint *p, const char *name, const double *box, double seconds,
                   int repeat, double *out) {
#ifdef MOI_IMAGES
    int index, count;
    double duration;
    char *path = moi_asset_path(name);
    if (!path) return 0;
    SDL_Surface *frame = moi_decode_gif(path, seconds, repeat != 0, &index, &count, &duration);
    SDL_free(path);
    if (!frame) return 0;
    if (repeat < 0) {
        out[0] = frame->w;
        out[1] = frame->h;
        out[2] = count;
        out[3] = duration;
        return 1;
    }
    char *key = NULL;
    if (SDL_asprintf(&key, ":gif:%d:%s", index, name) < 0) return 0;
    SDL_Texture *texture = moi_texture_find(key);
    if (!texture) texture = moi_texture_put(key, SDL_DuplicateSurface(frame));
    SDL_free(key);
    if (!texture || !moi_blit(p, texture, (float)box[0], (float)box[1],
                              (float)box[2], (float)box[3], 0xffffff)) return 0;
    return index + 1;
#else
    return SDL_SetError("Add a GIF asset to the project and rebuild");
#endif
}

// Two immutable uniform sets let alternate filtered and ordinary images
// share the SDL batch without overwriting uniforms still needed by a draw.
static void init_filter(void) {
    media->tried_filter = true;
    if (!media->device) return;
    SDL_GPUShaderFormat formats = SDL_GetGPUShaderFormats(media->device);
    SDL_GPUShaderCreateInfo info = {0};
#ifdef MOI_HAS_spv
    if (formats & SDL_GPU_SHADERFORMAT_SPIRV) {
        info.code = image_spv;
        info.code_size = sizeof(image_spv);
        info.format = SDL_GPU_SHADERFORMAT_SPIRV;
    }
#endif
#ifdef MOI_HAS_dxil
    if (formats & SDL_GPU_SHADERFORMAT_DXIL) {
        info.code = image_dxil;
        info.code_size = sizeof(image_dxil);
        info.format = SDL_GPU_SHADERFORMAT_DXIL;
    }
#endif
#ifdef MOI_HAS_msl
    if (formats & SDL_GPU_SHADERFORMAT_MSL) {
        info.code = image_msl;
        info.code_size = sizeof(image_msl) - 1;
        info.format = SDL_GPU_SHADERFORMAT_MSL;
    }
#endif
    if (!info.code) return;
    info.entrypoint = info.format == SDL_GPU_SHADERFORMAT_MSL ? "main0" : "main";
    info.stage = SDL_GPU_SHADERSTAGE_FRAGMENT;
    info.num_samplers = 1;
    info.num_uniform_buffers = 1;
    media->filter = SDL_CreateGPUShader(media->device, &info);
    if (!media->filter) return;
    SDL_GPURenderStateCreateInfo state = {0};
    state.fragment_shader = media->filter;
    for (int i = 0; i < 2; ++i) {
        const float weights[] = {.2126f, .7152f, .0722f, (float)i};
        media->effects[i] = SDL_CreateGPURenderState(media->renderer, &state);
        if (media->effects[i] && !SDL_SetGPURenderStateFragmentUniforms(media->effects[i], 0, weights, sizeof(weights))) {
            SDL_DestroyGPURenderState(media->effects[i]);
            media->effects[i] = NULL;
        }
    }
}

static SDL_Texture *filtered_image(const char *name, int mode) {
    char *key = NULL;
    if (SDL_asprintf(&key, ":filter%d:%s", mode, name) < 0) return NULL;
    SDL_Texture *texture = moi_texture_find(key);
    if (!texture) {
        SDL_Surface *rgba = rgba_image(name);
        if (rgba) {
            for (int y = 0; y < rgba->h; ++y) {
                Uint8 *p = (Uint8 *)rgba->pixels + y * rgba->pitch;
                for (int x = 0; x < rgba->w; ++x, p += 4) {
                    if (mode == 0) {
                        Uint8 luma = (Uint8)((2126*p[0] + 7152*p[1] + 722*p[2] + 5000) / 10000);
                        p[0] = p[1] = p[2] = luma;
                    } else {
                        for (int c = 0; c < 3; ++c) p[c] = 255 - p[c];
                    }
                }
            }
            texture = moi_texture_put(key, rgba);
        }
    }
    SDL_free(key);
    return texture;
}

static int moi_image_effect(const MoiPaint *p, const char *name, const double *box, int mode) {
    if (mode < 0 || mode >= 2) return 0;
    if (!media->tried_filter) init_filter();
    if (media->effects[mode] && SDL_SetGPURenderState(media->renderer, media->effects[mode])) {
        int ok = moi_image(p, name, box);
        return SDL_SetGPURenderState(media->renderer, NULL) && ok ? 2 : 0;
    }
    SDL_Texture *tex = filtered_image(name, mode);
    return tex && moi_blit(p, tex, (float)box[0], (float)box[1], (float)box[2], (float)box[3], 0xffffff);
}

static int font_pixels(double size, double *scale) {
    if (!(size > 0 && size <= 1024)) return 0;
    float sx, sy;
    if (!SDL_GetRenderScale(media->renderer, &sx, &sy)) return 0;
    int px = SDL_max(1, (int)SDL_round(size * sy));
    if (px > 1024) {
        SDL_SetError("Font exceeds 1024 pixels");
        return 0;
    }
    *scale = px / size;
#ifdef _WIN32
    // DirectWrite already rounded the em to a device pixel size. Keep its
    // coverage mask at native resolution, including 125% and 150% scaling.
    if (sy > 0) *scale = sy;
#endif
    return px;
}

static int moi_carets(const char *text, const char *font, double size, int units, double *out) {
    double scale;
    int px = font_pixels(size, &scale);
    if (!px || units < 0 || units > 16384) return 0;
    char *path = *font ? moi_asset_path(font) : SDL_strdup("");
    bool ok = path && moi_text_stops(text, path, px, units, out);
    SDL_free(path);
    if (ok) for (int i = 0; i < 2*units + 2; ++i) out[i] /= scale;
    return ok;
}

// Cache the shaped line independent of position. A leading
// colon cannot occur in image keys. The font path cannot contain one either.
static char *label_key(const char *text, const char *font, int px, int weight, char *local, size_t capacity) {
    // Keep common label lookups allocation-free. Long and Unicode keys
    // must still match in full, even if they share the same prefix.
    char *key = local;
    int bytes = SDL_snprintf(local, capacity, ":%d:%d:%s:%s", px, weight, font, text);
    if (bytes < 0) return NULL;
    if ((size_t)bytes >= capacity &&
        SDL_asprintf(&key, ":%d:%d:%s:%s", px, weight, font, text) < 0) return NULL;
    return key;
}

// A white foreground lets the platform tell us whether this particular
// shaped line has intrinsic color. This also handles fallback fonts, emoji
// presentation selectors and joined sequences without a Unicode allowlist.
static bool white_mask(SDL_Surface *surface) {
    for (int y = 0; y < surface->h; ++y) {
        Uint32 *row = (Uint32 *)((Uint8 *)surface->pixels + y*surface->pitch);
        for (int x = 0; x < surface->w; ++x) {
            Uint32 a = row[x] >> 24;
#ifdef __ANDROID__
            if (a && (row[x] & 0xffffff) != 0xffffff) return false;
#else
            if ((row[x] & 0xffffff) != a * 0x010101) return false;
#endif
            row[x] |= 0xffffff;
        }
    }
    return true;
}

#ifndef __ANDROID__
static void straight_alpha(SDL_Surface *surface) {
    for (int y = 0; y < surface->h; ++y) {
        Uint32 *row = (Uint32 *)((Uint8 *)surface->pixels + y*surface->pitch);
        for (int x = 0; x < surface->w; ++x) {
            Uint32 pixel = row[x], a = pixel >> 24;
            if (a && a < 255) {
                Uint32 rgb = 0;
                for (int shift = 0; shift < 24; shift += 8) {
                    Uint32 c = (pixel >> shift) & 255;
                    rgb |= SDL_min(255u, (c * 255 + a/2) / a) << shift;
                }
                row[x] = (a << 24) | rgb;
            }
        }
    }
}
#endif

static SDL_Texture *label(const char *text, const char *font, double size, int weight, double *scale, int *tint) {
    int px = font_pixels(size, scale);
    if (!px) return NULL;
    char local[256], *key = label_key(text, font, px, weight, local, sizeof(local));
    if (!key) return NULL;
    Entry *entry = find_texture(key, *tint);
    SDL_Texture *texture = entry ? entry->texture : NULL;
    int foreground = entry ? entry->foreground : -1;
    if (entry) COUNT(TEXT_HIT);
    if (!entry) {
        COUNT(TEXT_MISS);
#ifdef MOI_RENDER_BENCHMARK
        Uint64 start = SDL_GetTicksNS();
#endif
        char *path = *font ? moi_asset_path(font) : SDL_strdup("");
        SDL_Surface *surface = path ? moi_render_text(text, path, px, weight, 0xffffff) : NULL;
        if (surface && !white_mask(surface)) {
            // Only mixed/color lines need the platform to apply the text
            // color. Tinting the entire texture would darken the emoji too.
            foreground = *tint;
            SDL_DestroySurface(surface);
            surface = moi_render_text(text, path, px, weight, foreground);
#ifndef __ANDROID__
            if (surface) straight_alpha(surface);
#endif
        }
        SDL_free(path);
#ifdef MOI_RENDER_BENCHMARK
        stats[RASTER_NS] += SDL_GetTicksNS() - start;
#endif
        texture = put_texture(key, surface, foreground);
    }
    if (foreground >= 0) *tint = 0xffffff;
    if (key != local) SDL_free(key);
    return texture;
}

static int moi_measure(const char *text, const char *font, double size, int weight, double *out) {
    double scale;
    int px = font_pixels(size, &scale);
    if (!px) return 0;
    char local[sizeof(media->sizes[0].key)], *key = label_key(text, font, px, weight, local, sizeof(local));
    if (!key) return 0;
    SDL_Texture *t = moi_texture_find(key);
    if (t) {
        COUNT(SIZE_HIT);
        out[0] = t->w / scale;
        out[1] = t->h / scale;
        if (key != local) SDL_free(key);
        return 1;
    }
    Uint32 hash = SDL_murmur3_32(key, SDL_strlen(key), 0);
    if (key == local) {
        for (int i = 0; i < SIZE_SLOTS; ++i) {
            if (media->sizes[i].hash == hash && SDL_strcmp(media->sizes[i].key, key) == 0) {
                COUNT(SIZE_HIT);
                out[0] = media->sizes[i].width / scale;
                out[1] = media->sizes[i].height / scale;
                return 1;
            }
        }
    }
    char *path = *font ? moi_asset_path(font) : SDL_strdup("");
    COUNT(SIZE_MISS);
    bool ok = path && moi_measure_text(text, path, px, weight, out);
    SDL_free(path);
    if (key != local) SDL_free(key);
    else if (ok) {
        LabelSize *entry = &media->sizes[media->next_size++ % SIZE_SLOTS];
        SDL_strlcpy(entry->key, key, sizeof(entry->key));
        entry->hash = hash;
        entry->width = out[0];
        entry->height = out[1];
    }
    if (!ok) return 0;
    out[0] /= scale;
    out[1] /= scale;
    return 1;
}

static int moi_label(const MoiPaint *p, const char *text, const char *font,
                     double size, double x, double y, int tint, int weight) {
    double scale;
    SDL_Texture *t = label(text, font, size, weight, &scale, &tint);
    if (!t) return 0;
#ifndef __ANDROID__
    // Snap only unscaled, axis-aligned labels, after canvas translation.
    // Linear sampling at half pixels would blur an already antialiased edge.
    if (p->a == 1 && p->d == 1 && p->b == 0 && p->c == 0) {
        x = SDL_round((x + p->tx) * scale) / scale - p->tx;
        y = SDL_round((y + p->ty) * scale) / scale - p->ty;
    }
#endif
    return moi_blit(p, t, (float)x, (float)y, (float)(t->w/scale), (float)(t->h/scale), tint);
}

void moi_media_init(SDL_Renderer *ren) {
    media->renderer = ren;
    media->device = SDL_strcmp(SDL_GetRendererName(ren), SDL_GPU_RENDERER) == 0 ? SDL_GetGPURendererDevice(ren) : NULL;
    moi_effects_init(ren, media->device);
}

void moi_media_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_label); BIND(moi_measure); BIND(moi_carets);
    BIND(moi_texture_uploads);
#ifdef MOI_RENDER_BENCHMARK
    BIND(moi_cache_stat);
#endif
    BIND(moi_backdrop_begin); BIND(moi_backdrop_end); BIND(moi_backdrop_reuse); BIND(moi_panel);
    BIND(moi_overlay_begin); BIND(moi_overlay_end);
    BIND(moi_asset); BIND(moi_image_size); BIND(moi_image);
    BIND(moi_shader_image); BIND(moi_region); BIND(moi_masked); BIND(moi_bitmap);
    BIND(moi_image_effect); BIND(moi_svg); BIND(moi_gif);
#undef BIND
}
