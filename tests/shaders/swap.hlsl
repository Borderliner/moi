Texture2D source : register(t0, space2);
SamplerState sampling : register(s0, space2);
cbuffer Filter : register(b0, space3) { float4 gain; };
float4 main(float4 color : TEXCOORD0, float2 uv : TEXCOORD1) : SV_Target {
    return color * source.Sample(sampling, uv).bgra * gain;
}
