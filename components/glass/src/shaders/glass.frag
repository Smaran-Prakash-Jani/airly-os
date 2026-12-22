#version 140

// Airly Glass: the last blur step, drawn straight onto the screen, with the material on top.
#include "sdf.glsl"

uniform sampler2D texUnit;   // the blurred background at half resolution
uniform sampler2D sharpUnit; // the background as it is, at full resolution
uniform float clarity;       // how much of the sharp background shows: clear (Liquid) glass
uniform mat4 colorMatrix;    // saturation and contrast
uniform float offset;
uniform vec2 halfpixel;
uniform vec4 box;            // centre (xy) and half size (zw), device pixels
uniform vec4 cornerRadius;   // top-left, top-right, bottom-left, bottom-right
uniform float opacity;
uniform float edgeWidth;     // width of the curved edge in device pixels; 0 turns refraction off
uniform float refraction;    // how far the curved edge pulls the image inwards, as a share of edgeWidth
uniform float dispersion;    // colour split along the edge, as a share of the refraction
uniform float grain;         // fine grain against banding
uniform vec2 textureSize;    // size of the area behind the glass, device pixels
uniform sampler2D coverageUnit; // the window as the genie or the wobble bends it
uniform float covered;        // 1: the glass only where that window is
uniform vec4 coverageMap;     // from uv to that picture: scale (xy) and offset (zw)
uniform vec2 coverageEdge;    // alpha of the window's shadow (no glass) and of the window (all glass)

in vec2 uv;
in vec2 vertex;

out vec4 fragColor;

vec4 upsample(vec2 at)
{
    vec4 sum = texture(texUnit, at + vec2(-halfpixel.x * 2.0, 0.0) * offset);
    sum += texture(texUnit, at + vec2(-halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, at + vec2(0.0, halfpixel.y * 2.0) * offset);
    sum += texture(texUnit, at + vec2(halfpixel.x, halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, at + vec2(halfpixel.x * 2.0, 0.0) * offset);
    sum += texture(texUnit, at + vec2(halfpixel.x, -halfpixel.y) * offset) * 2.0;
    sum += texture(texUnit, at + vec2(0.0, -halfpixel.y * 2.0) * offset);
    sum += texture(texUnit, at + vec2(-halfpixel.x, -halfpixel.y) * offset) * 2.0;
    return sum / 12.0;
}

// What shows through the glass at `at`: the blurred background, or for clear glass mostly the
// background as it is, so the glass reads by its edge, as in a pane of real glass.
// `clear` is the share of the sharp background at this pixel.
vec4 behind(vec2 at, float clear)
{
    vec4 soft = upsample(at);
    return clear > 0.0 ? mix(soft, texture(sharpUnit, at), clear) : soft;
}

vec4 tap(vec2 at, float clear)
{
    vec4 soft = texture(texUnit, at);
    return clear > 0.0 ? mix(soft, texture(sharpUnit, at), clear) : soft;
}

float cornerAt(vec2 d)
{
    return d.x > 0.0 ? (d.y < 0.0 ? cornerRadius.y : cornerRadius.w)
                     : (d.y < 0.0 ? cornerRadius.x : cornerRadius.z);
}

// Outward direction of the rounded box's edge nearest to p.
vec2 edgeNormal(vec2 p)
{
    vec2 d = p - box.xy;
    vec2 q = abs(d) - box.zw + vec2(cornerAt(d));
    vec2 n = (q.x > 0.0 && q.y > 0.0) ? normalize(q) : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    return n * vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
}

float hash(vec2 p)
{
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main(void)
{
    float f = sdfRoundedBox(vertex, box.xy, box.zw, cornerRadius);

    vec4 color;
    if (edgeWidth > 0.0 && f > -edgeWidth) {
        // The curved edge: like the rim of a thick lens, it pulls the image inwards,
        // more the closer it gets to the edge. Red bends a little more than blue.
        float t = 1.0 - clamp(-f / edgeWidth, 0.0, 1.0);
        vec2 shift = edgeNormal(vertex) * (t * t * edgeWidth * refraction) / textureSize;
        shift.y = -shift.y; // texture rows run bottom-up
        vec2 at = uv - shift;
        // Towards the very edge the bent image softens, so the split colours glow as soft
        // fringes rather than hard lines.
        float clear = clarity * (1.0 - 0.75 * t);
        color = behind(at, clear);
        if (dispersion > 0.0) {
            color.r = tap(at - shift * dispersion, clear).r;
            color.b = tap(at + shift * dispersion, clear).b;
        }
    } else {
        color = behind(uv, clarity);
    }

    color = color * colorMatrix;
    color.rgb += (hash(gl_FragCoord.xy) - 0.5) * grain;
    color *= opacity;

    // Anti-aliased rounded shape.
    float df = max(fwidth(f), 0.0001);
    color *= 1.0 - clamp(0.5 + f / df, 0.0, 1.0);

    // The genie's bent window: its own alpha, above the faint shadow around it.
    if (covered > 0.0) {
        color *= smoothstep(coverageEdge.x, coverageEdge.y, texture(coverageUnit, uv * coverageMap.xy + coverageMap.zw).a);
    }

    fragColor = color;
}
