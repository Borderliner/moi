Texture2D source : register(t0, space2);
SamplerState sampling : register(s0, space2);
cbuffer Filter : register(b0, space3) { float4 weights; };
// SDL_shadercross maps the two vertex outputs to TEXCOORD0 and TEXCOORD1.
float4 main(float4 color : TEXCOORD0, float2 uv : TEXCOORD1) : SV_Target {
    float4 p = source.Sample(sampling, uv);
    float3 rgb = weights.w > 0.0 ? 1.0 - p.rgb : dot(p.rgb, weights.xyz).xxx;
    return color * float4(rgb, p.a);
}
