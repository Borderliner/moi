#include "media.h"
#include "geometry.h"
#include "text.h"
#include <scheme.h>

// A calendar over a task list needs more than 64 small label masks.
// Limit the entry metadata separately from the unchanged texture budget.
enum { SLOTS = 128, MAX_PIXELS = 2 * 1024 * 1024 };
typedef struct {
    char *key;
    SDL_Texture *texture;
    Uint64 last;
    int pixels;
} Entry;

static Entry cache[SLOTS];
static int total;
static Uint64 clock_id;
static Uint64 uploads;
static SDL_Renderer *renderer;

static Uint64 moi_texture_uploads(void) { return uploads; }

static void release(Entry *entry) {
    if (!entry->texture) return;
    SDL_DestroyTexture(entry->texture);
    SDL_free(entry->key);
    total -= entry->pixels;
    SDL_zerop(entry);
}

void moi_media_clear(void) {
    for (int i = 0; i < SLOTS; ++i) release(&cache[i]);
}

static Entry *oldest(void) {
    Entry *victim = NULL;
    for (int i = 0; i < SLOTS; ++i) {
        Entry *e = &cache[i];
        if (e->texture && (!victim || e->last < victim->last)) victim = e;
    }
    return victim;
}

static SDL_Texture *lookup(const char *key) {
    for (int i = 0; i < SLOTS; ++i) {
        if (cache[i].texture && SDL_strcmp(cache[i].key, key) == 0) {
            cache[i].last = ++clock_id;
            return cache[i].texture;
        }
    }
    return NULL;
}

static SDL_Texture *upload(const char *key, SDL_Surface *surface) {
    if (!surface) return NULL;
    if (surface->h <= 0 || surface->w > MAX_PIXELS / surface->h) {
        SDL_DestroySurface(surface);
        SDL_SetError("Canvas resource exceeds 2 megapixels");
        return NULL;
    }
    int pixels = surface->w * surface->h;
    while (total + pixels > MAX_PIXELS) release(oldest());
    Entry *entry = NULL;
    for (int i = 0; i < SLOTS; ++i) {
        if (!cache[i].texture) { entry = &cache[i]; break; }
    }
    if (!entry) {
        entry = oldest();
        release(entry);
    }
    SDL_Texture *texture = SDL_CreateTextureFromSurface(renderer, surface);
    SDL_DestroySurface(surface);
    if (!texture) return NULL;
    entry->key = SDL_strdup(key);
    if (!entry->key) {
        SDL_DestroyTexture(texture);
        return NULL;
    }
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);
    entry->texture = texture;
    entry->last = ++clock_id;
    entry->pixels = pixels;
    total += pixels;
    ++uploads;
    return texture;
}

static char *asset_path(const char *name) {
    char *path = NULL;
#ifdef _WIN32
    const char *root = SDL_GetBasePath();
    if (!root) return NULL;
#else
    const char *root = "";
#endif
    if (SDL_asprintf(&path, "%scontent/%s", root, name) < 0) return NULL;
    return path;
}

static int moi_asset(const char *name, void *data, int capacity) {
    char *path = asset_path(name);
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
    SDL_Texture *texture = lookup(name);
    if (texture) return texture;
    char *path = asset_path(name);
    if (!path) return NULL;
    texture = upload(name, SDL_LoadPNG(path));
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

// Cache a white coverage mask independent of tint and position. A leading
// colon cannot occur in image keys. The font path cannot contain one either.
static SDL_Texture *label(const char *text, const char *font, double size, double *scale) {
    float sx, sy;
    if (!SDL_GetRenderScale(renderer, &sx, &sy)) return NULL;
    int px = SDL_max(1, (int)SDL_round(size * sy));
    if (px > 1024) {
        SDL_SetError("Font exceeds 1024 pixels");
        return NULL;
    }
    *scale = px / size;
#ifdef _WIN32
    // DirectWrite already rounded the em to a device pixel size. Keep its
    // coverage mask at native resolution, including 125% and 150% scaling.
    if (sy > 0) *scale = sy;
#endif
    char *key = NULL;
    if (SDL_asprintf(&key, ":%d:%s:%s", px, font, text) < 0) return NULL;
    SDL_Texture *texture = lookup(key);
    if (!texture) {
        char *path = *font ? asset_path(font) : SDL_strdup("");
        SDL_Surface *surface = path ? moi_render_text(text, path, px) : NULL;
        SDL_free(path);
        if (surface) {
            for (int y = 0; y < surface->h; ++y) {
                Uint32 *row = (Uint32 *)((Uint8 *)surface->pixels + y*surface->pitch);
                for (int x = 0; x < surface->w; ++x) row[x] |= 0xffffff;
            }
            texture = upload(key, surface);
        }
    }
    SDL_free(key);
    return texture;
}

static int moi_measure(const char *text, const char *font, double size, double *out) {
    double scale;
    SDL_Texture *t = label(text, font, size, &scale);
    if (!t) return 0;
    out[0] = t->w / scale;
    out[1] = t->h / scale;
    return 1;
}

static int moi_label(const MoiPaint *p, const char *text, const char *font,
                     double size, double x, double y, int tint) {
    double scale;
    SDL_Texture *t = label(text, font, size, &scale);
    if (!t) return 0;
#ifdef _WIN32
    // Snap only unscaled, axis-aligned labels, after canvas translation.
    // Linear sampling at half pixels would blur an already antialiased edge.
    if (p->a == 1 && p->d == 1 && p->b == 0 && p->c == 0) {
        x = SDL_round((x + p->tx) * scale) / scale - p->tx;
        y = SDL_round((y + p->ty) * scale) / scale - p->ty;
    }
#endif
    return moi_blit(p, t, (float)x, (float)y, (float)(t->w/scale), (float)(t->h/scale), tint);
}

void moi_media_init(SDL_Renderer *ren) { renderer = ren; }

void moi_media_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_label); BIND(moi_measure);
    BIND(moi_texture_uploads);
    BIND(moi_asset); BIND(moi_image_size); BIND(moi_image);
#undef BIND
}
