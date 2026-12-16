#include "rendering/geometry.h"
#include "rendering/media.h"
#include <scheme.h>
#include <float.h>

static SDL_Renderer *renderer;

void moi_geometry_init(SDL_Renderer *ren) {
    renderer = ren;
    SDL_SetRenderDrawBlendMode(ren, SDL_BLENDMODE_BLEND);
}

static SDL_FColor color(int rgb, float alpha) {
    SDL_FColor value = {((rgb >> 16) & 255) / 255.f, ((rgb >> 8) & 255) / 255.f,
                        (rgb & 255) / 255.f, alpha};
    return value;
}

static void map_uv(SDL_Vertex *v, int n) {
    float x0 = FLT_MAX, y0 = FLT_MAX, x1 = -FLT_MAX, y1 = -FLT_MAX;
    for (int i = 0; i < n; ++i) {
        SDL_FPoint point = v[i].position;
        x0 = SDL_min(point.x, x0); x1 = SDL_max(point.x, x1);
        y0 = SDL_min(point.y, y0); y1 = SDL_max(point.y, y1);
    }
    for (int i = 0; i < n; ++i) {
        v[i].tex_coord.x = x1 > x0 ? (v[i].position.x-x0)/(x1-x0) : 0;
        v[i].tex_coord.y = y1 > y0 ? (v[i].position.y-y0)/(y1-y0) : 0;
    }
}

// All shapes, images and shaped text share this submission path. Keep the
// clip fixed in canvas space, independent of subsequent transforms.
static bool submit(const MoiPaint *p, SDL_Texture *texture, SDL_Vertex *v, int n,
                   const int *indices, int count) {
    if (p->alpha <= 0 && p->blend != 3) return true;
    bool clipped = p->right >= 0;
    bool had_clip = clipped && SDL_RenderClipEnabled(renderer);
    // Preserve other renderers' clip state. For interior geometry, avoid
    // a pair of state changes that can split SDL's existing draw batches.
    bool interior = clipped && !had_clip;
    for (int i = 0; i < n; ++i) {
        float x = v[i].position.x, y = v[i].position.y;
        v[i].position.x = (float)(p->a * x + p->c * y + p->tx);
        v[i].position.y = (float)(p->b * x + p->d * y + p->ty);
        if (interior) {
            interior = v[i].position.x >= p->left + 1 && v[i].position.x <= p->right - 1 &&
                       v[i].position.y >= p->top + 1 && v[i].position.y <= p->bottom - 1;
        }
        v[i].color.a *= (float)p->alpha;
    }
    // The software renderer can bypass the draw blend mode on opaque
    // untextured triangles. Use the same texture blend path for every shape.
    if (!texture && p->blend != 0) {
        texture = moi_white_texture();
        if (!texture) return false;
        map_uv(v, n);
    }
    if (interior) clipped = false;
    SDL_Rect old;
    if (clipped) {
        if (p->left >= p->right || p->top >= p->bottom) return true;
        SDL_Rect r = {(int)SDL_floor(p->left), (int)SDL_floor(p->top), 0, 0};
        r.w = (int)SDL_ceil(p->right) - r.x;
        r.h = (int)SDL_ceil(p->bottom) - r.y;
        if (had_clip) SDL_GetRenderClipRect(renderer, &old);
        if (!SDL_SetRenderClipRect(renderer, &r)) return false;
    }
    bool ok;
    if (p->blend != 0) {
        SDL_BlendMode mode = p->blend == 1 ? SDL_BLENDMODE_ADD :
                             p->blend == 2 ? SDL_BLENDMODE_MUL : SDL_BLENDMODE_NONE;
        SDL_BlendMode old_mode;
        ok = SDL_GetTextureBlendMode(texture, &old_mode);
        if (ok) {
            ok = SDL_SetTextureBlendMode(texture, mode);
            if (ok) ok = SDL_RenderGeometry(renderer, texture, v, n, indices, count);
            ok = SDL_SetTextureBlendMode(texture, old_mode) && ok;
        }
    } else {
        ok = SDL_RenderGeometry(renderer, texture, v, n, indices, count);
    }
    if (clipped) SDL_SetRenderClipRect(renderer, had_clip ? &old : NULL);
    return ok;
}

bool moi_blit(const MoiPaint *p, SDL_Texture *texture, float x, float y,
              float width, float height, int tint) {
    return moi_blit_region(p, texture, x, y, width, height, tint, 0, 0, 1, 1);
}

bool moi_blit_region(const MoiPaint *p, SDL_Texture *texture, float x, float y, float width,
                     float height, int tint, float u, float top, float right, float bottom) {
    SDL_FColor ink = color(tint, 1);
    SDL_Vertex v[] = {{{x,y}, ink, {u,top}}, {{x+width,y}, ink, {right,top}},
                      {{x+width,y+height}, ink, {right,bottom}}, {{x,y+height}, ink, {u,bottom}}};
    const int indices[] = {0,1,2, 0,2,3};
    return submit(p, texture, v, 4, indices, 6);
}

static float cross(SDL_FPoint a, SDL_FPoint b, SDL_FPoint c) {
    return (b.x-a.x)*(c.y-a.y) - (b.y-a.y)*(c.x-a.x);
}

// Ear clipping for a single simple contour. Accept either winding.
static int triangulate(SDL_Vertex *v, int n, int *out) {
    int ids[512], count = 0;
    double area = 0;
    for (int i = 0; i < n; ++i) {
        SDL_FPoint a = v[i].position, b = v[(i+1)%n].position;
        area += (double)a.x*b.y - (double)a.y*b.x;
    }
    for (int i = 0; i < n; ++i) ids[i] = area > 0 ? i : n-1-i;
    while (n > 2) {
        int i;
        for (i = 0; i < n; ++i) {
            int a = ids[(i+n-1)%n], b = ids[i], c = ids[(i+1)%n];
            SDL_FPoint u = v[a].position, w = v[b].position, z = v[c].position;
            if (cross(u,w,z) <= 0) continue;
            bool blocked = false;
            for (int j = 0; j < n; ++j) {
                int k = ids[j];
                if (k == a || k == b || k == c) continue;
                SDL_FPoint p = v[k].position;
                if (cross(u,w,p) >= 0 && cross(w,z,p) >= 0 && cross(z,u,p) >= 0) {
                    blocked = true;
                    break;
                }
            }
            if (!blocked) {
                out[count++] = a; out[count++] = b; out[count++] = c;
                SDL_memmove(ids+i, ids+i+1, (n-i-1)*sizeof(int));
                break;
            }
        }
        if (i == n) return 0;
        --n;
    }
    return count;
}

static bool shade(SDL_Vertex *v, int n, int start, int end, int horizontal,
                  const double *stops, SDL_Texture **texture) {
    *texture = NULL;
    if (horizontal >= 2) {
        *texture = moi_gradient(stops, horizontal);
        if (!*texture) return false;
        map_uv(v, n);
        for (int i = 0; i < n; ++i) v[i].color = color(0xffffff, 1);
        return true;
    }
    SDL_FColor a = color(start, 1), b = color(end, 1);
    float low = FLT_MAX, high = -FLT_MAX;
    for (int i = 0; i < n; ++i) {
        float x = horizontal ? v[i].position.x : v[i].position.y;
        low = SDL_min(x, low);
        high = SDL_max(x, high);
    }
    for (int i = 0; i < n; ++i) {
        float x = horizontal ? v[i].position.x : v[i].position.y;
        float t = high > low ? (x-low)/(high-low) : 0;
        v[i].color.r = a.r + (b.r-a.r)*t;
        v[i].color.g = a.g + (b.g-a.g)*t;
        v[i].color.b = a.b + (b.b-a.b)*t;
        v[i].color.a = 1;
    }
    return true;
}

static int moi_path(const MoiPaint *p, const double *points, int n, int a, int b, int axis, const double *stops) {
    if (n < 3 || n > 512) return SDL_SetError("Expected 3 to 512 points");
    SDL_Vertex v[512] = {0};
    int indices[3*512];
    for (int i = 0; i < n; ++i) {
        v[i].position.x = (float)points[2*i];
        v[i].position.y = (float)points[2*i+1];
    }
    int count = triangulate(v, n, indices);
    if (!count) return SDL_SetError("Degenerate or intersecting path");
    SDL_Texture *texture;
    if (!shade(v, n, a, b, axis, stops, &texture)) return 0;
    return submit(p, texture, v, n, indices, count);
}

// A rounded box has at most 24 segments per corner. Its unit normals
// depend only on tessellation, never on the renderer, size or DPI.
// The SDL render thread owns this fixed table (under 20 KiB).
static const SDL_FPoint *corner_normals(int steps) {
    static SDL_FPoint table[25][100];
    static bool ready[25];
    if (!ready[steps]) {
        int n = 0;
        for (int corner = 0; corner < 4; ++corner) {
            for (int j = 0; j <= steps; ++j) {
                float angle = SDL_PI_F + (corner + j/(float)SDL_max(steps,1))*(SDL_PI_F/2);
                table[steps][n].x = SDL_cosf(angle);
                table[steps][n++].y = SDL_sinf(angle);
            }
        }
        ready[steps] = true;
    }
    return table[steps];
}

static int moi_round(const MoiPaint *p, const double *box, int a, int b, int axis, const double *stops) {
    float x = (float)box[0], y = (float)box[1], w = (float)box[2], h = (float)box[3];
    float r = SDL_min((float)box[4], SDL_min(w,h)*0.5f);
    if (w <= 0 || h <= 0) return 1;
    SDL_Vertex v[2*4*25] = {0};
    int indices[9*4*25], n = 0, count = 0;
    int steps = r > 0 ? (int)SDL_clamp(SDL_ceilf(SDL_sqrtf(r)*2), 3, 24) : 0;
    const SDL_FPoint *normals = corner_normals(steps);
    for (int corner = 0; corner < 4; ++corner) {
        float cx = (corner == 0 || corner == 3) ? x+r : x+w-r;
        float cy = corner < 2 ? y+r : y+h-r;
        for (int j = 0; j <= steps; ++j) {
            v[n].position.x = cx + r*normals[n].x;
            v[n].position.y = cy + r*normals[n].y;
            ++n;
        }
    }
    SDL_Texture *texture;
    if (!shade(v, n, a, b, axis, stops, &texture)) return 0;
    for (int i = 2; i < n; ++i) {
        indices[count++] = 0; indices[count++] = i-1; indices[count++] = i;
    }
    // Fade the last physical pixel at curved edges.
    if (r > 0) {
        float sx, sy;
        SDL_GetRenderScale(renderer, &sx, &sy);
        float fringe = 0.8f / SDL_max(sx, 0.1f);
        for (int i = 0; i < n; ++i) {
            int j = (i+1)%n;
            v[i+n] = v[i];
            v[i+n].position.x += fringe*normals[i].x;
            v[i+n].position.y += fringe*normals[i].y;
            v[i+n].color.a = 0;
            indices[count++] = i; indices[count++] = j; indices[count++] = j+n;
            indices[count++] = i; indices[count++] = j+n; indices[count++] = i+n;
        }
    }
    return submit(p, texture, v, r > 0 ? n*2 : n, indices, count);
}

static const char *moi_render_error(void) { return SDL_GetError(); }
void moi_geometry_register(void) {
    Sforeign_symbol("moi_round", (void *)moi_round);
    Sforeign_symbol("moi_path", (void *)moi_path);
    Sforeign_symbol("moi_render_error", (void *)moi_render_error);
}
