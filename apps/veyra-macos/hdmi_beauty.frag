// SPDX-License-Identifier: GPL-3.0-only
// SkinSoft selection and the BeautyApply detail/texture blend, adapted from
// shaders/Beauty.hlsli and shaders/BeautyApply.hlsl for the SDR preview.
#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 color;
layout(binding=1) uniform sampler2D source;
layout(std140,binding=0) uniform Params {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 smoothing;
    vec4 skinRange;
    vec4 hueAndLight;
    float radius;
    float showMask;
} u;

const vec3 luma = vec3(0.2126, 0.7152, 0.0722);

vec3 rgbToHsv(vec3 rgb) {
    const vec4 offsets = vec4(0.0, -1.0/3.0, 2.0/3.0, -1.0);
    vec4 p = mix(vec4(rgb.bg, offsets.wz), vec4(rgb.gb, offsets.xy), step(rgb.b, rgb.g));
    vec4 q = mix(vec4(p.xyw, rgb.r), vec4(rgb.r, p.yzx), step(p.x, rgb.r));
    float delta = q.x - min(q.w, q.y);
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * delta + 0.00001)), delta / (q.x + 0.00001), q.x);
}

float rangeMask(float value, float low, float high, float soft) {
    return smoothstep(low-soft, low+soft, value) * (1.0 - smoothstep(high-soft, high+soft, value));
}

float skinMask(vec3 rgb) {
    vec3 hsv = rgbToHsv(rgb);
    float soft = max(u.hueAndLight.z * 0.18, 0.001);
    float distance = abs(hsv.x - u.hueAndLight.x);
    float hue = 1.0 - smoothstep(max(u.hueAndLight.y-soft, 0.0), u.hueAndLight.y+soft, min(distance, 1.0-distance));
    return hue * rangeMask(hsv.y, u.skinRange.x, u.skinRange.y, soft)
               * rangeMask(dot(rgb, luma), u.skinRange.z, u.skinRange.w, soft);
}

void main() {
    vec4 base = texture(source, qt_TexCoord0);
    color = base * u.qt_Opacity;
    if (base.a <= 0.001) return;

    vec3 rgb = clamp(base.rgb / base.a, 0.0, 1.0);
    float mask = skinMask(rgb);
    if (mask <= 0.0) return;
    vec3 result = rgb;
    if (u.smoothing.x > 0.0) {
        if (u.radius > 0.0 && u.smoothing.y > 0.0) {
            vec2 extent = vec2(textureSize(source, 0));
            vec2 stepUv = vec2(extent.y / extent.x, 1.0) * (u.radius / 1080.0);
            vec3 sum = rgb;
            float weights = 1.0;
            for (int y = -1; y <= 1; ++y) {
                for (int x = -1; x <= 1; ++x) {
                    if (x == 0 && y == 0) continue;
                    vec4 tap = texture(source, qt_TexCoord0 + vec2(x, y) * stepUv);
                    vec3 neighbor = tap.rgb / max(tap.a, 0.001);
                    vec3 delta = neighbor - rgb;
                    float weight = exp(-0.5 * float(x*x + y*y) - 30.0 * dot(delta, delta)) * tap.a;
                    sum += neighbor * weight;
                    weights += weight;
                }
            }
            vec3 blurred = sum / weights;
            float protection = 1.0 - smoothstep(0.02, 0.22, length(rgb - blurred) * u.smoothing.z * 3.0);
            result = mix(rgb, blurred, mask * u.smoothing.y * protection * (1.0 - mask * u.smoothing.w));
        }
        float light = dot(result, luma);
        if (light > 0.0001 && light < 1.0 && u.hueAndLight.w > 0.0)
            result *= pow(light, 1.0 / (1.0 + 0.6 * u.hueAndLight.w * mask)) / light;
        result = mix(rgb, result, u.smoothing.x);
    }
    result = mix(result, vec3(1.0, 0.15, 0.85), u.showMask * 0.45 * mask);
    color = vec4(clamp(result, 0.0, 1.0) * base.a, base.a) * u.qt_Opacity;
}
