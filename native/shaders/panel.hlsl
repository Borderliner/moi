Texture2D source : register(t0, space2);
SamplerState sampling : register(s0, space2);
cbuffer Panel : register(b0, space3) { float4 panel; float4 region; };
float3 samplePair(float2 center, float2 delta) {
    return source.Sample(sampling, center + delta).rgb + source.Sample(sampling, center - delta).rgb;
}
float4 main(float4 color : TEXCOORD0, float2 uv : TEXCOORD1) : SV_Target {
    // Negative spread describes the padding around a shadow. Glass draws
    // inside its original rectangle, with a soft edge one logical unit wide.
    float pad = max(-panel.w, 0.0);
    float2 offset = abs(uv - 0.5) * panel.xy - panel.xy * 0.5 + panel.z + pad;
    float d = length(max(offset, 0.0)) + min(max(offset.x, offset.y), 0.0) - panel.z;
    float fade = pad > 0.0 ? pad : 0.5;
    float coverage = panel.z < 0.0 ? 1.0 : 1.0 - smoothstep(-fade, fade, d);
    float3 rgb = color.rgb;
    if (panel.w == 0.0) {
        rgb *= source.Sample(sampling, region.xy + uv * region.zw).rgb;
    } else if (panel.w > 0.0) {
        float2 center = region.xy + uv * region.zw;
        float2 stepSize = region.zw * panel.w / panel.xy;
        // Opposite pairs on the same six-point rings, at radii 0.4 and 0.85.
        // Static offsets avoid a per-pixel loop and trigonometry in SPIR-V.
        float3 sum = source.Sample(sampling, center).rgb * 0.16;
        sum += samplePair(center, stepSize * float2(0.4, 0.0)) * 0.09;
        sum += samplePair(center, stepSize * float2(0.2, 0.34641016)) * 0.09;
        sum += samplePair(center, stepSize * float2(-0.2, 0.34641016)) * 0.09;
        sum += samplePair(center, stepSize * float2(0.73612159, 0.425)) * 0.05;
        sum += samplePair(center, stepSize * float2(0.0, 0.85)) * 0.05;
        sum += samplePair(center, stepSize * float2(-0.73612159, 0.425)) * 0.05;
        rgb *= sum;
    }
    return float4(rgb, color.a * coverage);
}
