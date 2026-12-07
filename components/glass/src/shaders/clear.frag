#version 140

// Vanguard Glass, Liquid Clear: an app window drawn over the glass behind it.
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

in vec2 texcoord0;

out vec4 fragColor;

// 8-bit colours plus rounding of anti-aliased edges
const float tolerance = 1.25 / 255.0;

void main()
{
    vec4 tex = texture(sampler, texcoord0);

    if (clarity > 0.0 && tex.a > 0.004) {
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

    tex = sourceEncodingToNitsInDestinationColorspace(tex);
    tex = adjustSaturation(tex);
    tex *= modulation;

    fragColor = nitsToDestinationEncoding(tex);
}
