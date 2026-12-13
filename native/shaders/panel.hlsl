Texture2D source : register(t0, space2);
SamplerState sampling : register(s0, space2);
cbuffer Panel : register(b0, space3) { float4 panel; float4 region; };
float4 main(float4 color : TEXCOORD0, float2 uv : TEXCOORD1) : SV_Target {
    // Negative spread describes the padding around a shadow. Glass draws
    // inside its original rectangle, with a soft edge one logical unit wide.
    float pad = max(-panel.w, 0.0);
    float2 offset = abs(uv - 0.5) * panel.xy - panel.xy * 0.5 + panel.z + pad;
    float d = length(max(offset, 0.0)) + min(max(offset.x, offset.y), 0.0) - panel.z;
    float fade = pad > 0.0 ? pad : 0.5;
    float coverage = 1.0 - smoothstep(-fade, fade, d);
    float3 rgb = color.rgb;
    if (panel.w > 0.0) {
        float2 center = region.xy + uv * region.zw;
        float2 stepSize = region.zw * panel.w / panel.xy;
        // Two staggered rings around the sample. Weights sum to one.
        float3 sum = source.Sample(sampling, center).rgb * 0.16;
        [unroll] for (int i = 0; i < 6; ++i) {
            float angle = float(i) * 1.04719755;
            float2 inner = float2(cos(angle), sin(angle)) * 0.4;
            float2 outer = float2(cos(angle + 0.52359878), sin(angle + 0.52359878)) * 0.85;
            sum += source.Sample(sampling, center + stepSize * inner).rgb * 0.09;
            sum += source.Sample(sampling, center + stepSize * outer).rgb * 0.05;
        }
        rgb *= sum;
    }
    return float4(rgb, color.a * coverage);
}
