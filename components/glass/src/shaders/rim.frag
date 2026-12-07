#version 140

// The lit rim of the glass, drawn over the window: a thin line of light that is brightest
// where the edge faces the light (top left), with a fainter bounce on the opposite side.
#include "sdf.glsl"

uniform vec4 box;
uniform vec4 cornerRadius;
uniform float opacity;
uniform float rimStrength;
uniform float scale;

in vec2 uv;
in vec2 vertex;

out vec4 fragColor;

float cornerAt(vec2 d)
{
    return d.x > 0.0 ? (d.y < 0.0 ? cornerRadius.y : cornerRadius.w)
                     : (d.y < 0.0 ? cornerRadius.x : cornerRadius.z);
}

vec2 edgeNormal(vec2 p)
{
    vec2 d = p - box.xy;
    vec2 q = abs(d) - box.zw + vec2(cornerAt(d));
    vec2 n = (q.x > 0.0 && q.y > 0.0) ? normalize(q) : (q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
    return n * vec2(d.x < 0.0 ? -1.0 : 1.0, d.y < 0.0 ? -1.0 : 1.0);
}

void main(void)
{
    float f = sdfRoundedBox(vertex, box.xy, box.zw, cornerRadius);
    float depth = -f;
    float line = 1.25 * scale;
    if (depth > line * 4.0) {
        discard;
    }

    vec2 light = normalize(vec2(-0.55, -1.0)); // from the top left; y points down
    float facing = dot(edgeNormal(vertex), light);
    float lit = 0.08 + 0.55 * max(facing, 0.0) + 0.18 * max(-facing, 0.0);

    float edge = 1.0 - smoothstep(0.0, line, depth);
    float glow = (1.0 - smoothstep(0.0, line * 4.0, depth)) * 0.32;
    float inside = 1.0 - clamp(0.5 + f / max(fwidth(f), 0.0001), 0.0, 1.0);

    float a = (edge + glow) * lit * rimStrength * opacity * inside;
    fragColor = vec4(a, a, a, a); // white, premultiplied
}
