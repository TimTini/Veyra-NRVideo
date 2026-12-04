// FXAA medium / high / ultra (FXAA_PRESET 3 / 4 / 5, set by the build) for
// Veyra's anti-aliasing effect (#53).
//
// Ported from SAOG0721/Magpie d687997 src/Effects/FXAA (FXAA.hlsli and
// FXAA_{Medium,High,Ultra}.hlsl, GPL-3.0), itself ported from
// https://github.com/libretro/slang-shaders/blob/master/anti-aliasing/shaders/fxaa.slang
// Veyra changes: the luma comes from the perceptual luma texture
// (AntiAlias.hlsli), scaled to FxaaLuma()'s 0..2.963 range for neutral colours
// so the thresholds keep their meaning; the neighbourhood average and the final
// blend use the linear working colour; one pixel per thread instead of 2x2
// gather blocks; the centre's alpha is kept. Magpie's copy omitted the NVIDIA
// notice of the libretro source; it is restored here:
/**
 * @license
 * Copyright (c) 2011 NVIDIA Corporation. All rights reserved.
 *
 * TO  THE MAXIMUM  EXTENT PERMITTED  BY APPLICABLE  LAW, THIS SOFTWARE  IS PROVIDED
 * *AS IS*  AND NVIDIA AND  ITS SUPPLIERS DISCLAIM  ALL WARRANTIES,  EITHER  EXPRESS
 * OR IMPLIED, INCLUDING, BUT NOT LIMITED  TO, NONINFRINGEMENT,IMPLIED WARRANTIES OF
 * MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE.  IN NO EVENT SHALL  NVIDIA
 * OR ITS SUPPLIERS BE  LIABLE  FOR  ANY  DIRECT, SPECIAL,  INCIDENTAL,  INDIRECT,  OR
 * CONSEQUENTIAL DAMAGES WHATSOEVER (INCLUDING, WITHOUT LIMITATION,  DAMAGES FOR LOSS
 * OF BUSINESS PROFITS, BUSINESS INTERRUPTION, LOSS OF BUSINESS INFORMATION, OR ANY
 * OTHER PECUNIARY LOSS) ARISING OUT OF THE  USE OF OR INABILITY  TO USE THIS SOFTWARE,
 * EVEN IF NVIDIA HAS BEEN ADVISED OF THE POSSIBILITY OF SUCH DAMAGES.
 */

/*
FXAA_PRESET - Choose compile-in knob preset 0-5.
------------------------------------------------------------------------------
FXAA_EDGE_THRESHOLD - The minimum amount of local contrast required
                      to apply algorithm.
                      1.0/3.0  - too little
                      1.0/4.0  - good start
                      1.0/8.0  - applies to more edges
                      1.0/16.0 - overkill
------------------------------------------------------------------------------
FXAA_EDGE_THRESHOLD_MIN - Trims the algorithm from processing darks.
                          Perf optimization.
                          1.0/32.0 - visible limit (smaller isn't visible)
                          1.0/16.0 - good compromise
                          1.0/12.0 - upper limit (seeing artifacts)
------------------------------------------------------------------------------
FXAA_SEARCH_STEPS - Maximum number of search steps for end of span.
------------------------------------------------------------------------------
FXAA_SEARCH_THRESHOLD - Controls when to stop searching.
                        1.0/4.0 - seems to be the best quality wise
------------------------------------------------------------------------------
FXAA_SUBPIX_TRIM - Controls sub-pixel aliasing removal.
                   1.0/2.0 - low removal
                   1.0/3.0 - medium removal
                   1.0/4.0 - default removal
                   1.0/8.0 - high removal
                   0.0 - complete removal
------------------------------------------------------------------------------
FXAA_SUBPIX_CAP - Insures fine detail is not completely removed.
                  This is important for the transition of sub-pixel detail,
                  like fences and wires.
                  3.0/4.0 - default (medium amount of filtering)
                  7.0/8.0 - high amount of filtering
                  1.0 - no capping of sub-pixel aliasing removal
*/
#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 color;
layout(binding=1) uniform sampler2D source;
layout(std140,binding=0) uniform Params { mat4 qt_Matrix; float qt_Opacity; int quality; } u;
#define FXAA_EDGE_THRESHOLD 0.125
#define FXAA_EDGE_THRESHOLD_MIN (u.quality == 0 ? 0.0625 : 1./24.)
#define FXAA_SEARCH_STEPS (16 + 8*u.quality)
#define FXAA_SEARCH_THRESHOLD 0.25
#define FXAA_SUBPIX_TRIM 0.25
#define FXAA_SUBPIX_TRIM_SCALE (1./0.75)
#define FXAA_SUBPIX_CAP 0.75
float FxaaLumaSample(vec2 uv) { return dot(texture(source,uv).rgb,vec3(.2126,.7152,.0722))*2.963210702; }
vec3 FxaaColorAt(ivec2 p) { return texelFetch(source,clamp(p,ivec2(0),textureSize(source,0)-1),0).rgb; }
float FxaaLumaAt(ivec2 p) { return dot(FxaaColorAt(p),vec3(.2126,.7152,.0722))*2.963210702; }
void main() {
    ivec2 extent = textureSize(source,0);
    ivec2 p = ivec2(qt_TexCoord0*vec2(extent));
    vec2 inputPt = 1./vec2(extent);
    vec2 pos = qt_TexCoord0;
    vec4 center = texture(source,pos);
    float lumaN = FxaaLumaAt(p + ivec2(0, -1));
    float lumaW = FxaaLumaAt(p + ivec2(-1, 0));
    float lumaM = FxaaLumaAt(p);
    float lumaE = FxaaLumaAt(p + ivec2(1, 0));
    float lumaS = FxaaLumaAt(p + ivec2(0, 1));
    float rangeMin = min(lumaM, min(min(lumaN, lumaW), min(lumaS, lumaE)));
    float rangeMax = max(lumaM, max(max(lumaN, lumaW), max(lumaS, lumaE)));

    float range = rangeMax - rangeMin;
    if (range < max(FXAA_EDGE_THRESHOLD_MIN, rangeMax * FXAA_EDGE_THRESHOLD)) {
        color = center * u.qt_Opacity;
        return;
    }
    vec3 rgbL = FxaaColorAt(p + ivec2(0, -1)) + FxaaColorAt(p + ivec2(-1, 0)) + center.rgb +
        FxaaColorAt(p + ivec2(1, 0)) + FxaaColorAt(p + ivec2(0, 1));

    float lumaL = (lumaN + lumaW + lumaE + lumaS) * 0.25;
    float rangeL = abs(lumaL - lumaM);
    float blendL = max(0.0, (rangeL / range) - FXAA_SUBPIX_TRIM) * FXAA_SUBPIX_TRIM_SCALE;
    blendL = min(FXAA_SUBPIX_CAP, blendL);

    rgbL += FxaaColorAt(p + ivec2(-1, -1)) + FxaaColorAt(p + ivec2(1, -1)) +
        FxaaColorAt(p + ivec2(-1, 1)) + FxaaColorAt(p + ivec2(1, 1));
    rgbL *= 1.0 / 9.0;

    float lumaNW = FxaaLumaAt(p + ivec2(-1, -1));
    float lumaNE = FxaaLumaAt(p + ivec2(1, -1));
    float lumaSW = FxaaLumaAt(p + ivec2(-1, 1));
    float lumaSE = FxaaLumaAt(p + ivec2(1, 1));

    float edgeVert =
        abs((0.25 * lumaNW) + (-0.5 * lumaN) + (0.25 * lumaNE)) +
        abs((0.50 * lumaW) + (-1.0 * lumaM) + (0.50 * lumaE)) +
        abs((0.25 * lumaSW) + (-0.5 * lumaS) + (0.25 * lumaSE));
    float edgeHorz =
        abs((0.25 * lumaNW) + (-0.5 * lumaW) + (0.25 * lumaSW)) +
        abs((0.50 * lumaN) + (-1.0 * lumaM) + (0.50 * lumaS)) +
        abs((0.25 * lumaNE) + (-0.5 * lumaE) + (0.25 * lumaSE));

    bool horzSpan = edgeHorz >= edgeVert;
    float lengthSign = horzSpan ? -inputPt.y : -inputPt.x;

    if (!horzSpan) {
        lumaN = lumaW;
        lumaS = lumaE;
    }

    float gradientN = abs(lumaN - lumaM);
    float gradientS = abs(lumaS - lumaM);
    lumaN = (lumaN + lumaM) * 0.5;
    lumaS = (lumaS + lumaM) * 0.5;

    if (gradientN < gradientS) {
        lumaN = lumaS;
        gradientN = gradientS;
        lengthSign *= -1.0;
    }

    vec2 posN;
    posN.x = pos.x + (horzSpan ? 0.0 : lengthSign * 0.5);
    posN.y = pos.y + (horzSpan ? lengthSign * 0.5 : 0.0);

    gradientN *= FXAA_SEARCH_THRESHOLD;

    vec2 posP = posN;
    vec2 offNP = horzSpan ? vec2(inputPt.x, 0.0) : vec2(0.0, inputPt.y);
    float lumaEndN = lumaN;
    float lumaEndP = lumaN;
    bool doneN = false;
    bool doneP = false;
    posN += offNP * vec2(-1.0, -1.0);
    posP += offNP * vec2(1.0, 1.0);

    for (int i = 0; i < FXAA_SEARCH_STEPS; i++) {
        if (!doneN) {
            lumaEndN = FxaaLumaSample(posN);
        }
        if (!doneP) {
            lumaEndP = FxaaLumaSample(posP);
        }

        doneN = doneN || (abs(lumaEndN - lumaN) >= gradientN);
        doneP = doneP || (abs(lumaEndP - lumaN) >= gradientN);

        if (doneN && doneP) {
            break;
        }
        if (!doneN) {
            posN -= offNP;
        }
        if (!doneP) {
            posP += offNP;
        }
    }

    float dstN = horzSpan ? pos.x - posN.x : pos.y - posN.y;
    float dstP = horzSpan ? posP.x - pos.x : posP.y - pos.y;
    bool directionN = dstN < dstP;
    lumaEndN = directionN ? lumaEndN : lumaEndP;

    if (((lumaM - lumaN) < 0.0) == ((lumaEndN - lumaN) < 0.0)) {
        lengthSign = 0.0;
    }

    float spanLength = (dstP + dstN);
    dstN = directionN ? dstN : dstP;
    float subPixelOffset = (0.5 + (dstN * (-1.0 / spanLength))) * lengthSign;
    vec3 rgbF = texture(source, vec2(
        pos.x + (horzSpan ? 0.0 : subPixelOffset),
        pos.y + (horzSpan ? subPixelOffset : 0.0))).rgb;
    color = vec4(mix(rgbF, rgbL, blendL), center.a) * u.qt_Opacity;
}
