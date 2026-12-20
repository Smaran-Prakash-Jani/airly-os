// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Airly OS
//
// Every effect of Airly Camera in one shader, chosen by `effect` (see Effects.qml for the names).
// Distortions move where the picture is read from; the rest change its colours.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    int effect;
    int mirrored;   // the picture flipped left to right, as in a mirror
    float time;     // seconds, for the moving effects
    vec2 texel;     // one pixel of the picture, in texture coordinates
    float aspect;   // width / height of the picture
};
layout(binding = 1) uniform sampler2D source;

const float PI = 3.14159265;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

vec3 pick(vec2 uv) { return texture(source, clamp(uv, 0.0, 1.0)).rgb; }

// Around the centre, with x scaled so circles stay round.
vec2 toCentre(vec2 uv) { return (uv - 0.5) * vec2(aspect, 1.0); }
vec2 fromCentre(vec2 p) { return p / vec2(aspect, 1.0) + 0.5; }

vec3 thermal(float t) {
    vec3 a = vec3(0.0, 0.0, 0.25), b = vec3(0.35, 0.0, 0.7), c = vec3(0.95, 0.1, 0.2), d = vec3(1.0, 0.75, 0.0), e = vec3(1.0, 1.0, 0.9);
    if (t < 0.25) return mix(a, b, t / 0.25);
    if (t < 0.5) return mix(b, c, (t - 0.25) / 0.25);
    if (t < 0.75) return mix(c, d, (t - 0.5) / 0.25);
    return mix(d, e, (t - 0.75) / 0.25);
}

float edges(vec2 uv) {
    float tl = luma(pick(uv + texel * vec2(-1, -1))), t = luma(pick(uv + texel * vec2(0, -1))), tr = luma(pick(uv + texel * vec2(1, -1)));
    float l = luma(pick(uv + texel * vec2(-1, 0))), r = luma(pick(uv + texel * vec2(1, 0)));
    float bl = luma(pick(uv + texel * vec2(-1, 1))), b = luma(pick(uv + texel * vec2(0, 1))), br = luma(pick(uv + texel * vec2(1, 1)));
    float gx = -tl - 2.0 * l - bl + tr + 2.0 * r + br;
    float gy = -tl - 2.0 * t - tr + bl + 2.0 * b + br;
    return length(vec2(gx, gy));
}

void main() {
    vec2 uv = qt_TexCoord0;
    if (mirrored != 0) uv.x = 1.0 - uv.x;

    // Distortions //////////////////////////////////////////////////////////////////////
    vec2 p = toCentre(uv);
    float r = length(p);
    float a = atan(p.y, p.x);
    if (effect == 14) {            // Fisheye: the middle bulges out
        float k = smoothstep(0.0, 0.62, r);
        uv = fromCentre(p * mix(0.35, 1.0, k));
    } else if (effect == 15) {     // Dent: the middle sinks in
        uv = fromCentre(p * mix(1.9, 1.0, smoothstep(0.0, 0.6, r)));
    } else if (effect == 16) {     // Twirl
        float turn = 2.6 * max(0.0, 1.0 - r / 0.62);
        float s = sin(turn), c = cos(turn);
        uv = fromCentre(mat2(c, -s, s, c) * p);
    } else if (effect == 17) {     // Squeeze: narrow in the middle
        p.x *= 1.0 + 1.1 * exp(-p.y * p.y * 6.0) * (1.0 - smoothstep(0.0, 0.5, abs(p.x)));
        uv = fromCentre(p);
    } else if (effect == 18) {     // Stretch: tall and thin
        uv = vec2(0.5 + (uv.x - 0.5) * 0.55, uv.y);
    } else if (effect == 19) {     // Mirror: the left half, twice
        uv.x = uv.x > 0.5 ? 1.0 - uv.x : uv.x;
    } else if (effect == 20) {     // Kaleidoscope: six mirrored slices
        float slice = PI / 3.0;
        float b = mod(a, slice);
        b = min(b, slice - b);
        uv = fromCentre(vec2(cos(b), sin(b)) * r);
    } else if (effect == 21) {     // Light Tunnel: the middle as it is, its edge streaming outwards
        float edge = 0.24;
        if (r > edge) uv = fromCentre(vec2(cos(a), sin(a)) * edge * (1.0 - 0.05 * (r - edge)));
    } else if (effect == 22) {     // Wave
        uv.x += sin(uv.y * 18.0 + time * 2.4) * 0.012;
        uv.y += sin(uv.x * 14.0 + time * 1.8) * 0.008;
    } else if (effect == 23) {     // Pixel: big square pixels
        vec2 cells = vec2(64.0 * aspect, 64.0);
        uv = (floor(uv * cells) + 0.5) / cells;
    }

    vec3 c = pick(uv);
    float y = luma(c);

    // Colours ////////////////////////////////////////////////////////////////////////
    if (effect == 1) {             // Warm
        c = c * vec3(1.1, 1.0, 0.84) + vec3(0.03, 0.01, 0.0);
    } else if (effect == 2) {      // Cool
        c = c * vec3(0.88, 1.0, 1.14) + vec3(0.0, 0.01, 0.03);
    } else if (effect == 3) {      // Vivid
        c = mix(vec3(y), c, 1.55);
        c = (c - 0.5) * 1.12 + 0.5;
    } else if (effect == 4) {      // Fade: soft, lifted shadows
        c = mix(vec3(y), c, 0.7) * 0.82 + 0.14;
    } else if (effect == 5) {      // Mono
        c = vec3(y);
    } else if (effect == 6) {      // Noir: hard black and white
        c = vec3(smoothstep(0.12, 0.88, y));
        c *= 1.0 - 0.45 * smoothstep(0.35, 0.85, r);
    } else if (effect == 7) {      // Sepia
        c = vec3(y) * vec3(1.07, 0.88, 0.66) + vec3(0.06, 0.03, 0.0);
    } else if (effect == 8) {      // Polaroid: warm, faded instant film (the frame is drawn around it)
        c = mix(vec3(y), c, 0.82);
        c = c * vec3(1.06, 1.0, 0.86) * 0.86 + vec3(0.1, 0.08, 0.05);
        c *= 1.0 - 0.3 * smoothstep(0.4, 0.9, r);
    } else if (effect == 9) {      // Comic: flat colours and ink lines
        c = floor(mix(vec3(y), c, 1.4) * 5.0 + 0.5) / 5.0;
        c *= 1.0 - smoothstep(0.35, 0.7, edges(uv));
    } else if (effect == 10) {     // Pop Art: four prints in four colours
        vec2 cell = floor(qt_TexCoord0 * 2.0);
        vec2 inner = fract(qt_TexCoord0 * 2.0);
        if (mirrored != 0) inner.x = 1.0 - inner.x;
        float t = smoothstep(0.25, 0.65, luma(pick(inner)));
        vec3 ink = cell.x < 0.5 ? (cell.y < 0.5 ? vec3(0.95, 0.2, 0.55) : vec3(0.1, 0.75, 0.85))
                               : (cell.y < 0.5 ? vec3(1.0, 0.85, 0.1) : vec3(0.45, 0.25, 0.9));
        c = mix(ink * 0.35, mix(ink, vec3(1.0), 0.55), t);
    } else if (effect == 11) {     // Thermal
        c = thermal(clamp(y * 1.15, 0.0, 1.0));
    } else if (effect == 12) {     // X-Ray
        c = vec3(1.0 - y) * vec3(0.72, 0.9, 1.0);
    } else if (effect == 13) {     // Glow: soft light around bright parts
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 12; ++i) {
            float t = float(i) * PI / 6.0;
            sum += pick(uv + vec2(cos(t), sin(t)) * texel * 9.0);
        }
        vec3 halo = sum / 12.0;
        c = mix(c, halo, 0.45) + pow(halo, vec3(2.0)) * 0.5;
    } else if (effect == 24) {     // Sketch: pencil lines on paper
        float e = edges(uv);
        c = vec3(0.97, 0.96, 0.93) * (1.0 - smoothstep(0.08, 0.5, e) * 0.85);
    }

    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
