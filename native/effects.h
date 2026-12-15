#pragma once
#include "geometry.h"

// One sampler and one uniform block, matching SDL's renderer vertex shader.
// Keep pipelines for the renderer lifetime. Uniforms may vary between draws.
typedef struct {
    SDL_GPUShader *shader;
    SDL_GPURenderState *state;
    float values[8];
    int count;
} MoiProgram;

void moi_effects_init(SDL_Renderer *renderer, SDL_GPUDevice *device);
void moi_effects_clear(void);
void moi_program_clear(MoiProgram *program);
bool moi_program_load(MoiProgram *program, const Uint8 *spv, size_t spv_size,
                      const Uint8 *dxil, size_t dxil_size);
bool moi_program_bind(MoiProgram *program, const float *values, int count);
bool moi_program_end(void);
bool moi_custom_bind(const char *name, const double *values);

int moi_backdrop_begin(int rgb);
int moi_backdrop_reuse(void);
int moi_backdrop_end(void);
int moi_overlay_begin(int replay, int show);
int moi_overlay_end(int show);
int moi_panel(const MoiPaint *paint, const double *box, int tint);
void moi_effects_end_frame(bool presented);
