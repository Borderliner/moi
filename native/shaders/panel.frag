#version 450
layout(location = 0) in vec4 color;
layout(location = 1) in vec2 uv;
layout(location = 0) out vec4 result;
layout(set = 2, binding = 0) uniform sampler2D source;
layout(set = 3, binding = 0, std140) uniform Panel { vec4 panel; vec4 region; };
void main() {
    // Negative spread describes the padding around a shadow. Glass draws
    // inside its original rectangle, with a soft edge one logical unit wide.
    float pad = max(-panel.w, 0.0);
    vec2 offset = abs(uv - vec2(0.5)) * panel.xy - panel.xy * 0.5 + panel.z + pad;
    float d = length(max(offset, vec2(0.0))) + min(max(offset.x, offset.y), 0.0) - panel.z;
    float fade = pad > 0.0 ? pad : 0.5;
    float coverage = 1.0 - smoothstep(-fade, fade, d);
    vec3 rgb = color.rgb;
    if (panel.w > 0.0) {
        vec2 center = region.xy + uv * region.zw;
        vec2 stepSize = region.zw * panel.w / panel.xy;
        // Two staggered rings around the sample. Weights sum to one.
        vec3 sum = texture(source, center).rgb * 0.16;
        for (int i = 0; i < 6; ++i) {
            float angle = float(i) * 1.04719755;
            vec2 inner = vec2(cos(angle), sin(angle)) * 0.4;
            vec2 outer = vec2(cos(angle + 0.52359878), sin(angle + 0.52359878)) * 0.85;
            sum += texture(source, center + stepSize * inner).rgb * 0.09;
            sum += texture(source, center + stepSize * outer).rgb * 0.05;
        }
        rgb *= sum;
    }
    result = vec4(rgb, color.a * coverage);
}
