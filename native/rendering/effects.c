#include "rendering/effects.h"
#include "rendering/media.h"

static SDL_Renderer *renderer;
static SDL_GPUDevice *device;
static SDL_GPUShaderFormat format;
static Uint64 serial;
typedef struct {
    char *name;
    Uint64 last;
    MoiProgram program;
} Custom;
static Custom custom[16];
static MoiProgram panel;
// SDL queues the render state by reference. Keep each panel's uniforms
// stable until presentation, sharing a single compiled fragment shader.
static SDL_GPURenderState *extra_panels[15];
static int panel_count;
static SDL_Texture *backdrop;
static SDL_Texture *frost;
static SDL_Texture *overlay;
static bool overlay_valid;
static float frost_x, frost_y;
static bool reused;
static float captured_sx, captured_sy;
static bool capturing, ready, attempted;

static void discard_backdrop(void) {
    if (overlay) SDL_DestroyTexture(overlay);
    overlay = NULL;
    overlay_valid = false;
    if (frost) SDL_DestroyTexture(frost);
    frost = NULL;
    frost_x = frost_y = 0;
    reused = false;
    if (backdrop) SDL_DestroyTexture(backdrop);
    backdrop = NULL;
    capturing = ready = false;
}

void moi_effects_init(SDL_Renderer *ren, SDL_GPUDevice *gpu) {
    renderer = ren;
    device = gpu;
    SDL_GPUShaderFormat formats = gpu ? SDL_GetGPUShaderFormats(gpu) : 0;
    format = (formats & SDL_GPU_SHADERFORMAT_SPIRV) ? SDL_GPU_SHADERFORMAT_SPIRV :
             (formats & SDL_GPU_SHADERFORMAT_DXIL) ? SDL_GPU_SHADERFORMAT_DXIL :
             (formats & SDL_GPU_SHADERFORMAT_MSL) ? SDL_GPU_SHADERFORMAT_MSL : 0;
}

void moi_program_clear(MoiProgram *program) {
    if (program->state) SDL_DestroyGPURenderState(program->state);
    if (program->shader) SDL_ReleaseGPUShader(device, program->shader);
    SDL_zerop(program);
}

void moi_effects_clear(void) {
    discard_backdrop();
    for (int i = 0; i < SDL_arraysize(extra_panels); ++i) {
        if (extra_panels[i]) SDL_DestroyGPURenderState(extra_panels[i]);
        extra_panels[i] = NULL;
    }
    panel_count = 0;
    moi_program_clear(&panel);
    attempted = false;
    for (int i = 0; i < SDL_arraysize(custom); ++i) {
        moi_program_clear(&custom[i].program);
        SDL_free(custom[i].name);
        SDL_zero(custom[i]);
    }
}

static bool load_program(MoiProgram *p, const Uint8 *code, size_t size, SDL_GPUShaderFormat type) {
    if (p->state) return true;
    SDL_GPUShaderCreateInfo info = {0};
    info.code = code;
    info.code_size = size;
    if (!info.code || !info.code_size) return false;
    info.format = type;
    info.stage = SDL_GPU_SHADERSTAGE_FRAGMENT;
    info.entrypoint = (type == SDL_GPU_SHADERFORMAT_MSL || type == SDL_GPU_SHADERFORMAT_METALLIB)
                    ? "main0" : "main";
    info.num_samplers = 1;
    info.num_uniform_buffers = 1;
    p->shader = SDL_CreateGPUShader(device, &info);
    if (!p->shader) return false;
    SDL_GPURenderStateCreateInfo state = {0};
    state.fragment_shader = p->shader;
    p->state = SDL_CreateGPURenderState(renderer, &state);
    if (!p->state) moi_program_clear(p);
    return p->state != NULL;
}

bool moi_program_bind(MoiProgram *p, const float *values, int count) {
    if (!p->state || (count != 4 && count != 8)) return false;
    size_t bytes = count * sizeof(float);
    if (count != p->count || SDL_memcmp(values, p->values, bytes)) {
        // The render queue can still reference this state from an earlier draw.
        if (p->count && !SDL_FlushRenderer(renderer)) return false;
        if (!SDL_SetGPURenderStateFragmentUniforms(p->state, 0, values, (Uint32)bytes)) return false;
        SDL_memcpy(p->values, values, bytes);
        p->count = count;
    }
    return SDL_SetGPURenderState(renderer, p->state);
}

bool moi_program_end(void) { return SDL_SetGPURenderState(renderer, NULL); }

static bool load_custom(MoiProgram *program, const char *name) {
    char *file = NULL;
    if (SDL_asprintf(&file, "shaders/%s.%s", name,
                     format == SDL_GPU_SHADERFORMAT_MSL ? "metallib" :
                     format == SDL_GPU_SHADERFORMAT_SPIRV ? "spv" : "dxil") < 0) return false;
    char *path = moi_asset_path(file);
    SDL_free(file);
    if (!path) return false;
    SDL_IOStream *src = SDL_IOFromFile(path, "rb");
    SDL_free(path);
    if (!src) return false;
    Sint64 n = SDL_GetIOSize(src);
    if (n <= 0 || n > 1024*1024) {
        SDL_CloseIO(src);
        return false;
    }
    size_t size;
    Uint8 *code = SDL_LoadFile_IO(src, &size, true);
    if (!code) return false;
    SDL_GPUShaderFormat type = format == SDL_GPU_SHADERFORMAT_MSL ? SDL_GPU_SHADERFORMAT_METALLIB : format;
    bool ok = load_program(program, code, size, type);
    SDL_free(code);
    return ok;
}

bool moi_custom_bind(const char *name, const double *values) {
    if (!format) return false;
    Custom *slot = &custom[0];
    for (int i = 0; i < SDL_arraysize(custom); ++i) {
        Custom *item = &custom[i];
        if (item->name && SDL_strcmp(item->name, name) == 0) {
            slot = item;
            break;
        }
        if (item->last < slot->last) slot = item;
    }
    if (!slot->name || SDL_strcmp(slot->name, name)) {
        if (slot->name && !SDL_FlushRenderer(renderer)) return false;
        moi_program_clear(&slot->program);
        SDL_free(slot->name);
        slot->name = SDL_strdup(name);
        if (!slot->name) return false;
        // Remember unavailable variants too. Do not retry I/O every frame.
        load_custom(&slot->program, name);
    }
    slot->last = ++serial;
    float v[] = {(float)values[0], (float)values[1], (float)values[2], (float)values[3]};
    return moi_program_bind(&slot->program, v, 4);
}

static bool have_panel(void) {
    if (!format) return false;
    if (attempted) return panel.state != NULL;
    attempted = true;
#ifdef MOI_HAS_spv
#include "panel.spv.h"
    if (format == SDL_GPU_SHADERFORMAT_SPIRV) return load_program(&panel, panel_spv, sizeof(panel_spv), format);
#endif
#ifdef MOI_HAS_dxil
#include "panel.dxil.h"
    if (format == SDL_GPU_SHADERFORMAT_DXIL) return load_program(&panel, panel_dxil, sizeof(panel_dxil), format);
#endif
#ifdef MOI_HAS_msl
#include "panel.msl.h"
    if (format == SDL_GPU_SHADERFORMAT_MSL) return load_program(&panel, panel_msl, sizeof(panel_msl) - 1, format);
#endif
    return false;
}

static bool capture_target(void) {
    SDL_RendererLogicalPresentation mode;
    int w, h;
    float sx, sy;
    if (!have_panel() || SDL_GetRenderTarget(renderer) ||
        !SDL_GetRenderLogicalPresentation(renderer, NULL, NULL, &mode) ||
        mode != SDL_LOGICAL_PRESENTATION_DISABLED ||
        !SDL_GetRenderOutputSize(renderer, &w, &h) || w <= 0 || h <= 0 ||
        w > (4 * 1024 * 1024) / h || !SDL_GetRenderScale(renderer, &sx, &sy)) return false;
    if (backdrop && (w != backdrop->w || h != backdrop->h)) discard_backdrop();
    if (!backdrop) {
        backdrop = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_TARGET, w, h);
        if (!backdrop || !SDL_SetTextureBlendMode(backdrop, SDL_BLENDMODE_BLEND) ||
            !SDL_SetTextureScaleMode(backdrop, SDL_SCALEMODE_LINEAR)) {
            discard_backdrop();
            return false;
        }
    }
    if (!SDL_SetRenderTarget(renderer, backdrop)) return false;
    if (SDL_SetRenderScale(renderer, sx, sy)) {
        captured_sx = sx;
        captured_sy = sy;
        return true;
    }
    SDL_SetRenderTarget(renderer, NULL);
    return false;
}

// Draw the background once, without reading any pixels back to the CPU.
// The fallback path renders the very same commands directly to the window.
int moi_backdrop_begin(int rgb) {
    overlay_valid = false;
    frost_x = frost_y = 0;
    reused = false;
    ready = false;
    capturing = capture_target();
    if (!SDL_SetRenderDrawColor(renderer, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, 255) ||
        !SDL_RenderClear(renderer)) {
        if (capturing) SDL_SetRenderTarget(renderer, NULL);
        capturing = false;
        return 0;
    }
    return capturing ? 2 : 1;
}

int moi_backdrop_end(void) {
    if (!capturing) return 1;
    capturing = false;
    ready = SDL_SetRenderTarget(renderer, NULL) && SDL_RenderTexture(renderer, backdrop, NULL, NULL);
    return ready;
}

int moi_backdrop_reuse(void) {
    int w, h;
    float sx, sy;
    SDL_RendererLogicalPresentation mode;
    if (!backdrop || capturing || SDL_GetRenderTarget(renderer) ||
        !SDL_GetRenderLogicalPresentation(renderer, NULL, NULL, &mode) ||
        mode != SDL_LOGICAL_PRESENTATION_DISABLED ||
        !SDL_GetRenderOutputSize(renderer, &w, &h) || w != backdrop->w || h != backdrop->h ||
        !SDL_GetRenderScale(renderer, &sx, &sy) || sx != captured_sx || sy != captured_sy) return 0;
    ready = SDL_RenderTexture(renderer, backdrop, NULL, NULL);
    reused = ready;
    return ready;
}

void moi_effects_end_frame(bool presented) {
    if (presented) panel_count = 0;
    if (!ready && backdrop && !capturing) discard_backdrop();
    ready = false;
}

// An overlay contains the source-over result on transparent black. Its
// RGB is already multiplied by alpha, including at rounded panel edges.
// 1 draws directly, 2 captures, 3 replayed an existing layer.
int moi_overlay_begin(int replay, int show) {
    if (!ready || !backdrop || SDL_GetRenderTarget(renderer)) return 1;
    if (replay && overlay_valid && (!show || SDL_RenderTexture(renderer, overlay, NULL, NULL))) return 3;
    overlay_valid = false;
    if (!overlay) {
        overlay = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_TARGET,
                                    backdrop->w, backdrop->h);
        if (!overlay) return 1;
        if (!SDL_SetTextureBlendMode(overlay, SDL_BLENDMODE_BLEND_PREMULTIPLIED)) {
            SDL_DestroyTexture(overlay);
            overlay = NULL;
            return 1;
        }
    }
    if (!SDL_SetRenderTarget(renderer, overlay)) return 1;
    if (SDL_SetRenderScale(renderer, captured_sx, captured_sy) &&
        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 0) && SDL_RenderClear(renderer)) return 2;
    return SDL_SetRenderTarget(renderer, NULL) ? 1 : 0;
}

int moi_overlay_end(int show) {
    if (!SDL_SetRenderTarget(renderer, NULL)) return 0;
    if (show) overlay_valid = SDL_RenderTexture(renderer, overlay, NULL, NULL);
    else {
        // Preparing the texture alone still leaves the first premultiplied
        // blend pipeline to be created on the animation's last frame.
        // Prime that path with transparent black, a source-over no-op.
        const SDL_FColor clear = {0, 0, 0, 0};
        const SDL_Vertex v[] = {
            {{0, 0}, clear, {0, 0}}, {{1, 0}, clear, {1, 0}}, {{0, 1}, clear, {0, 1}}
        };
        overlay_valid = SDL_RenderGeometry(renderer, overlay, v, 3, NULL, 0);
    }
    return overlay_valid;
}

static bool bind_panel(const float values[8]) {
    if (panel_count == 1 + SDL_arraysize(extra_panels)) {
        if (!SDL_FlushRenderer(renderer)) return false;
        panel_count = 0;
    }
    SDL_GPURenderState **slot = panel_count ? &extra_panels[panel_count - 1] : &panel.state;
    ++panel_count;
    if (!*slot) {
        SDL_GPURenderStateCreateInfo info = {0};
        info.fragment_shader = panel.shader;
        *slot = SDL_CreateGPURenderState(renderer, &info);
    }
    return *slot && SDL_SetGPURenderStateFragmentUniforms(*slot, 0, values, sizeof(float) * 8) &&
           SDL_SetGPURenderState(renderer, *slot);
}

// A large blur of an unchanged background is independent of panel location.
// Filter it once, at quarter resolution, then apply each panel's own mask
// at full resolution. Other radii use the original direct sampling path.
static int filter_backdrop(float rx, float ry) {
    if (frost_x > 0) return frost_x == rx && frost_y == ry;
    if (!reused || rx < 16 || ry < 16) return 0;
    if (!frost) {
        frost = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_TARGET,
                                  (backdrop->w + 3) / 4, (backdrop->h + 3) / 4);
        if (!frost) return 0;
    }
    SDL_Texture *previous = SDL_GetRenderTarget(renderer);
    if (!SDL_SetRenderTarget(renderer, frost)) return 0;
    float values[8] = {backdrop->w / rx, backdrop->h / ry, -1, 1, 0, 0, 1, 1};
    bool ok = bind_panel(values);
    if (ok) {
        ok = SDL_RenderTexture(renderer, backdrop, NULL, NULL);
        ok = moi_program_end() && ok;
    }
    if (!SDL_SetRenderTarget(renderer, previous)) return -1;
    if (!ok) return 0;
    frost_x = rx;
    frost_y = ry;
    return 1;
}

int moi_panel(const MoiPaint *p, const double *box, int tint) {
    float x = (float)box[0], y = (float)box[1], w = (float)box[2], h = (float)box[3];
    float corner = SDL_min((float)box[4], SDL_min(w, h) * .5f), spread = (float)box[5];
    if (w <= 0 || h <= 0 || !have_panel()) return 1;
    float values[8] = {w, h, corner, spread};
    SDL_Texture *texture;
    if (spread > 0) {
        // Only sample the matching portion of this frame's backdrop.
        if (!ready || p->b != 0 || p->c != 0) return 1;
        float sx, sy;
        if (!SDL_GetRenderScale(renderer, &sx, &sy)) return 1;
        int filtered = filter_backdrop(SDL_fabsf((float)p->a * sx * spread),
                                       SDL_fabsf((float)p->d * sy * spread));
        if (filtered < 0) return 0;
        if (filtered) values[3] = 0;
        sx /= backdrop->w;
        sy /= backdrop->h;
        values[4] = (float)(p->a*x + p->tx) * sx;
        values[5] = (float)(p->d*y + p->ty) * sy;
        values[6] = (float)(p->a*w) * sx;
        values[7] = (float)(p->d*h) * sy;
        texture = filtered ? frost : backdrop;
    } else {
        x += spread;
        y += spread;
        values[0] = w -= 2 * spread;
        values[1] = h -= 2 * spread;
        texture = moi_white_texture();
    }
    if (!texture || !bind_panel(values)) return 1;
    bool ok = moi_blit(p, texture, x, y, w, h, tint);
    return moi_program_end() && ok ? 2 : 0;
}
