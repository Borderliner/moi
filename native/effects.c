#include "effects.h"
#include "media.h"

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

void moi_effects_init(SDL_Renderer *ren, SDL_GPUDevice *gpu) {
    renderer = ren;
    device = gpu;
    SDL_GPUShaderFormat formats = gpu ? SDL_GetGPUShaderFormats(gpu) : 0;
    format = (formats & SDL_GPU_SHADERFORMAT_SPIRV) ? SDL_GPU_SHADERFORMAT_SPIRV :
             (formats & SDL_GPU_SHADERFORMAT_DXIL) ? SDL_GPU_SHADERFORMAT_DXIL : 0;
}

void moi_program_clear(MoiProgram *program) {
    if (program->state) SDL_DestroyGPURenderState(program->state);
    if (program->shader) SDL_ReleaseGPUShader(device, program->shader);
    SDL_zerop(program);
}

void moi_effects_clear(void) {
    for (int i = 0; i < SDL_arraysize(custom); ++i) {
        moi_program_clear(&custom[i].program);
        SDL_free(custom[i].name);
        SDL_zero(custom[i]);
    }
}

bool moi_program_load(MoiProgram *p, const Uint8 *spv, size_t spv_size,
                      const Uint8 *dxil, size_t dxil_size) {
    if (p->state) return true;
    if (!format) return false;
    bool vulkan = format == SDL_GPU_SHADERFORMAT_SPIRV;
    SDL_GPUShaderCreateInfo info = {0};
    info.code = vulkan ? spv : dxil;
    info.code_size = vulkan ? spv_size : dxil_size;
    if (!info.code || !info.code_size) return false;
    info.format = format;
    info.stage = SDL_GPU_SHADERSTAGE_FRAGMENT;
    info.entrypoint = "main";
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
    bool ok = moi_program_load(program, code, size, code, size);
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
