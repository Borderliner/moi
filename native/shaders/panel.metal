#include <metal_stdlib>
using namespace metal;

struct Input {
    float4 color [[user(locn0)]];
    float2 uv [[user(locn1)]];
};

fragment float4 main0(Input in [[stage_in]], texture2d<float> source [[texture(0)]],
                      sampler sampling [[sampler(0)]], constant float4 *params [[buffer(0)]]) {
    float4 panel = params[0], region = params[1];
    float pad = max(-panel.w, 0.0f);
    float2 offset = abs(in.uv - 0.5f) * panel.xy - panel.xy * 0.5f + panel.z + pad;
    float d = length(max(offset, 0.0f)) + min(max(offset.x, offset.y), 0.0f) - panel.z;
    float fade = pad > 0.0f ? pad : 0.5f;
    float coverage = panel.z < 0.0f ? 1.0f : 1.0f - smoothstep(-fade, fade, d);
    float3 rgb = in.color.rgb;
    float2 center = region.xy + in.uv * region.zw;
    if (panel.w == 0.0f) {
        rgb *= source.sample(sampling, center).rgb;
    } else if (panel.w > 0.0f) {
        float2 delta = region.zw * panel.w / panel.xy;
        // Six symmetric pairs match the blur kernel of the other backends.
        const float2 offsets[6] = {
            float2(0.4f, 0.0f), float2(0.2f, 0.34641016f), float2(-0.2f, 0.34641016f),
            float2(0.73612159f, 0.425f), float2(0.0f, 0.85f), float2(-0.73612159f, 0.425f)
        };
        float3 sum = source.sample(sampling, center).rgb * 0.16f;
        for (int i = 0; i < 6; ++i) {
            float2 shift = delta * offsets[i];
            sum += (source.sample(sampling, center + shift).rgb +
                    source.sample(sampling, center - shift).rgb) * (i < 3 ? 0.09f : 0.05f);
        }
        rgb *= sum;
    }
    return float4(rgb, in.color.a * coverage);
}
