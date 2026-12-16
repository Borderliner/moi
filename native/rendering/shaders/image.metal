#include <metal_stdlib>
using namespace metal;

struct Input {
    float4 color [[user(locn0)]];
    float2 uv [[user(locn1)]];
};

fragment float4 main0(Input in [[stage_in]], texture2d<float> source [[texture(0)]],
                      sampler sampling [[sampler(0)]], constant float4 &weights [[buffer(0)]]) {
    float4 p = source.sample(sampling, in.uv);
    float3 rgb = weights.w > 0.0f ? 1.0f - p.rgb : float3(dot(p.rgb, weights.xyz));
    return in.color * float4(rgb, p.a);
}
