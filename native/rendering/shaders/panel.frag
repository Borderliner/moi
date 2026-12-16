#version 450
layout(location = 0) in vec4 color;
layout(location = 1) in vec2 uv;
layout(location = 0) out vec4 result;
layout(set = 2, binding = 0) uniform sampler2D source;
layout(set = 3, binding = 0, std140) uniform Panel { vec4 panel; vec4 region; };
vec3 samplePair(vec2 center, vec2 delta) {
    return texture(source, center + delta).rgb + texture(source, center - delta).rgb;
}
void main() {
    // Negative spread describes the padding around a shadow. Glass draws
    // inside its original rectangle, with a soft edge one logical unit wide.
    float pad = max(-panel.w, 0.0);
    vec2 offset = abs(uv - vec2(0.5)) * panel.xy - panel.xy * 0.5 + panel.z + pad;
    float d = length(max(offset, vec2(0.0))) + min(max(offset.x, offset.y), 0.0) - panel.z;
    float fade = pad > 0.0 ? pad : 0.5;
    float coverage = panel.z < 0.0 ? 1.0 : 1.0 - smoothstep(-fade, fade, d);
    vec3 rgb = color.rgb;
    if (panel.w == 0.0) {
        rgb *= texture(source, region.xy + uv * region.zw).rgb;
    } else if (panel.w > 0.0) {
        vec2 center = region.xy + uv * region.zw;
        vec2 stepSize = region.zw * panel.w / panel.xy;
        // Opposite pairs on the same six-point rings, at radii 0.4 and 0.85.
        // Static offsets avoid a per-pixel loop and trigonometry in SPIR-V.
        vec3 sum = texture(source, center).rgb * 0.16;
        sum += samplePair(center, stepSize * vec2(0.4, 0.0)) * 0.09;
        sum += samplePair(center, stepSize * vec2(0.2, 0.34641016)) * 0.09;
        sum += samplePair(center, stepSize * vec2(-0.2, 0.34641016)) * 0.09;
        sum += samplePair(center, stepSize * vec2(0.73612159, 0.425)) * 0.05;
        sum += samplePair(center, stepSize * vec2(0.0, 0.85)) * 0.05;
        sum += samplePair(center, stepSize * vec2(-0.73612159, 0.425)) * 0.05;
        rgb *= sum;
    }
    result = vec4(rgb, color.a * coverage);
}
