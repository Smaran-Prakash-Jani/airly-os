#version 140

// The lit rim of the glass, drawn over the window: a thin line of light that is brightest
// where the edge faces the light (top left), with a fainter bounce on the opposite side.
#include "sdf.glsl"

uniform vec4 box;
uniform vec4 cornerRadius;
uniform float opacity;
uniform float rimStrength;
uniform float scale;
uniform float outline;      // strength of the dark outer pixel (more in dark mode)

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
    float depth = -f; // device pixels inside the edge
    // A crisp line one device pixel wide (two from 3x up), like the lit lip of a glass pane, and a
    // faint sheen just inside it: never a soft glow, so edges look sharp at any scale.
    float line = scale >= 2.75 ? 2.0 : 1.0;
    float sheenDepth = 1.5 * scale;
    if (depth > 2.0 * line + sheenDepth) {
        discard;
    }

    vec2 light = normalize(vec2(-0.55, -1.0)); // from the top left; y points down
    float facing = dot(edgeNormal(vertex), light);
    float lit = 0.10 + 0.62 * max(facing, 0.0) + 0.20 * max(-facing, 0.0);

    // Like a Mac's menus and panels: one dark pixel on the very edge sets the glass apart from
    // whatever is behind it, and the lit pixel just inside catches the light. Coverage is exact on
    // straight edges and anti-aliased only along the curve of the corners.
    float aa = max(fwidth(f), 0.0001);
    float inside = clamp(0.5 + depth / aa, 0.0, 1.0);
    float pastOuter = clamp(0.5 + (depth - line) / aa, 0.0, 1.0);
    float pastLit = clamp(0.5 + (depth - 2.0 * line) / aa, 0.0, 1.0);
    float outerCover = inside - pastOuter;
    float litCover = pastOuter - pastLit;
    float sheen = (1.0 - smoothstep(2.0 * line, 2.0 * line + sheenDepth, depth)) * pastLit * 0.12;

    float white = (litCover + sheen) * lit * rimStrength * opacity;
    float dark = outerCover * outline * opacity;
    fragColor = vec4(vec3(white), white + dark); // premultiplied: white light over a dark edge
}
