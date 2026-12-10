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
uniform float glow;         // strength of the light caught inside the edge (Liquid glass: 1)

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

// Share of this pixel that lies between depths a and b (device pixels inside the edge). Exact on
// straight edges, where the edge sits on whole pixels, and anti-aliased along the curved corners.
float band(float depth, float aa, float a, float b)
{
    return clamp(0.5 + (depth - a) / aa, 0.0, 1.0) - clamp(0.5 + (depth - b) / aa, 0.0, 1.0);
}

void main(void)
{
    float f = sdfRoundedBox(vertex, box.xy, box.zw, cornerRadius);
    float depth = -f; // device pixels inside the edge
    // A crisp line one device pixel wide (two from 3x up), like the lit lip of a glass pane, and a
    // soft glow inside it, as light caught in the thickness of the glass.
    float line = scale >= 2.75 ? 2.0 : 1.0;
    float glowDepth = 6.0 * scale;
    if (depth > 2.0 * line + glowDepth || depth < -1.0) {
        discard;
    }

    // Lit from the top left, with the light coming out again at the bottom right, as through a
    // block of glass: the two opposite corners shine.
    vec2 light = normalize(vec2(-0.55, -1.0)); // y points down
    float facing = dot(edgeNormal(vertex), light);
    // Every side keeps a clear share of the light, so the edge reads all the way round, even the
    // sides facing away over a light background: menus and popups (frosted glass) more than the
    // clear Liquid glass (glow 1), whose bent, colour-split edge shows where it is.
    float lit = mix(0.36, 0.22, glow) + 0.62 * pow(max(facing, 0.0), 1.3) + 0.34 * pow(max(-facing, 0.0), 1.6);

    // Like a Mac's menus and panels: one dark pixel on the very edge sets the glass apart from
    // whatever is behind it, and the lit pixel just inside catches the light.
    float aa = max(fwidth(f), 0.0001);
    float outerCover = band(depth, aa, 0.0, line);
    float litCover = band(depth, aa, line, 2.0 * line);
    float past = clamp(0.5 + (depth - 2.0 * line) / aa, 0.0, 1.0);
    float g = 1.0 - smoothstep(2.0 * line, 2.0 * line + glowDepth, depth);
    float inner = g * g * past * (0.09 + 0.07 * max(facing, 0.0) + 0.04 * max(-facing, 0.0)) * glow;

    float white = (litCover * lit + inner) * rimStrength * opacity;
    float dark = outerCover * outline * opacity;
    fragColor = vec4(vec3(white), white + dark); // premultiplied: white light over a dark edge
}
