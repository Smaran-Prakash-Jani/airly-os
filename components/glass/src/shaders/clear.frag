#version 140

// Airly Glass, Liquid Clear: an app window drawn over the glass behind it.
//
// Every pixel of the window's plain background colour (one of the colour scheme's background
// colours) turns partly see-through, by the clarity setting. Text stays solid: a pixel on the line
// between a background colour and its text colour is the soft edge of a letter, so only its
// background share turns see-through. Anything else (icons, pictures, buttons) stays as it is.

#include "colormanagement.glsl"
#include "saturation.glsl"

const int MaxKeys = 8;

uniform sampler2D sampler;
uniform vec4 modulation;

uniform int keyCount;
uniform vec3 keys[MaxKeys];     // background colours, sRGB 0..1
uniform vec3 inks[MaxKeys];     // the text colour that goes with each background
uniform float weights[MaxKeys]; // share of the clarity for each background
uniform float clarity;          // 0 = solid, 1 = all of the background is glass
// The Terminal draws its own background see-through, at terminalBase (its colour scheme's
// Opacity); here it becomes terminalTarget, the level picked (Terminal > Transparency...). 0 for
// other windows.
uniform float terminalBase;
uniform float terminalTarget;
// Going in or out of full screen or Fill, the window as it was before fades into the window as it is.
uniform sampler2D beforeUnit;
uniform vec4 beforeMap;    // from texcoord0 to that picture: scale (xy) and offset (zw)
uniform float beforeShare; // 1: all of it as it was; 0: as it is

in vec2 texcoord0;

out vec4 fragColor;

// 8-bit colours plus rounding of anti-aliased edges
const float tolerance = 1.25 / 255.0;

vec4 inside(sampler2D picture, vec2 at)
{
    vec2 within = step(vec2(0.0), at) * step(at, vec2(1.0));
    return texture(picture, at) * within.x * within.y;
}

vec4 cleared(vec4 tex)
{
    // The Terminal's background, and the soft edges of its letters: their see-through share moves
    // from the base to the target, so a letter keeps its edge and its core stays solid. Its own
    // frame (toolbar, tabs: solid pixels) is left to Liquid Clear, as in other apps.
    bool frame = true;
    if (terminalBase > 0.0 && tex.a > 0.004 && tex.a < 0.996) {
        frame = false;
        vec3 color = tex.rgb / tex.a;
        float a = tex.a >= terminalBase
            ? terminalTarget + (tex.a - terminalBase) * (1.0 - terminalTarget) / max(1.0 - terminalBase, 0.001)
            : tex.a * terminalTarget / terminalBase;
        tex = vec4(color * a, a);
    }

    if (frame && clarity > 0.0 && tex.a > 0.004) {
        vec3 color = tex.rgb / tex.a;
        float glass = 0.0;
        vec3 background = vec3(0.0);
        for (int i = 0; i < MaxKeys; ++i) {
            if (i >= keyCount) {
                break;
            }
            vec3 line = inks[i] - keys[i];
            float ink = clamp(dot(color - keys[i], line) / max(dot(line, line), 1e-6), 0.0, 1.0);
            float off = length(color - (keys[i] + ink * line));
            float fit = 1.0 - smoothstep(0.5 * tolerance, tolerance, off);
            float share = (1.0 - ink) * fit * weights[i];
            if (share > glass) {
                glass = share;
                background = keys[i];
            }
        }
        // Take that share of the background colour out, premultiplied.
        float removed = glass * clarity;
        tex = vec4((color - removed * background) * tex.a, (1.0 - removed) * tex.a);
    }
    return tex;
}

void main()
{
    // Each picture turns clear by itself, then they are mixed: a mix of two colours is no
    // background colour any more, and would stay solid.
    vec4 tex = beforeShare > 0.0
        ? mix(cleared(inside(sampler, texcoord0)), cleared(inside(beforeUnit, texcoord0 * beforeMap.xy + beforeMap.zw)), beforeShare)
        : cleared(texture(sampler, texcoord0));

    tex = sourceEncodingToNitsInDestinationColorspace(tex);
    tex = adjustSaturation(tex);
    tex *= modulation;

    fragColor = nitsToDestinationEncoding(tex);
}
