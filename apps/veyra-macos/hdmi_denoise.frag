// SPDX-License-Identifier: GPL-3.0-only
// SDR bilateral kernel adapted from Veyra's shaders/VideoDenoise.hlsl.
#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 color;
layout(binding=1) uniform sampler2D source;
layout(std140,binding=0) uniform Params {
    mat4 qt_Matrix;
    float qt_Opacity;
    float lumaStrength;
    float chromaStrength;
} u;
const vec3 luma = vec3(.2126,.7152,.0722);
vec3 linearRGB(vec3 c) {
    return mix(c / 12.92, pow((c+.055)/1.055, vec3(2.4)), greaterThan(c,vec3(.04045)));
}
void main() {
    vec2 uv = qt_TexCoord0;
    vec2 texel = 1.0 / vec2(textureSize(source,0));
    vec4 original = texture(source,uv);
    vec3 center = linearRGB(original.rgb);
    float light = dot(center,luma);
    vec3 total = vec3(0);
    float weights = 0;
    for (int y=-2;y<=2;y++) for(int x=-2;x<=2;x++) {
        vec3 diff = linearRGB(texture(source,uv+vec2(x,y)*texel).rgb)-center;
        float dy = dot(diff,luma);
        vec3 dc = (diff-dy)/(.015+.044*light);
        float dl = dy/(.006+.030*light);
        float w = exp(-.5*(float(x*x+y*y)+dl*dl+dot(dc,dc)));
        total += w*diff;
        weights += w;
    }
    vec3 delta = total/weights;
    float lum = dot(delta,luma);
    vec3 c = max(vec3(0),center+u.lumaStrength*lum+u.chromaStrength*(delta-lum));
    color = vec4(mix(12.92*c,1.055*pow(c,vec3(1./2.4))-.055,greaterThan(c,vec3(.0031308))),original.a)*u.qt_Opacity;
}
