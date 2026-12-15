#include <metal_stdlib>
using namespace metal;

struct Input {
    float4 color [[user(locn0)]];
    float2 uv [[user(locn1)]];
};

fragment float4 main0(Input in [[stage_in]], texture2d<float> source [[texture(0)]],
                      sampler sampling [[sampler(0)]], constant float4 &gain [[buffer(0)]]) {
    return in.color * source.sample(sampling, in.uv).bgra * gain;
}
