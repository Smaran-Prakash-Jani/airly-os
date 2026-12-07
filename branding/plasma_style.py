#!/usr/bin/env python3
"""Generates the Vanguard Plasma style: the shapes behind menus, popups, tooltips and the menu bar.

    python3 branding/plasma_style.py [system_files]

Plasma draws these as nine-slice frames (corners, edges, centre) from SVG elements with fixed ids.
Each frame here is a tinted rounded rectangle with a hairline edge; Vanguard Glass (KWin) draws the
blur, refraction and lit rim behind it, using the "mask-" elements as the glass shape. "translucent/"
is used while glass is on; the files beside it are the solid versions for when glass is off.
Colours come from the active colour scheme, so one set of files serves light and dark.
"""
import os
import sys

# name: (corner radius, tint opacity translucent, tint opacity solid, content margin, shadow)
FRAMES = {
    "dialogs/background": (14, 0.62, 0.98, 8, "menu"),
    "widgets/tooltip": (10, 0.72, 0.98, 6, "tip"),
    "widgets/panel-background": (0, 0.34, 0.97, 2, None),
}
EDGE_OPACITY = 0.13  # the hairline around frames, in the text colour
CENTRE = 8  # size of the stretchable middle pieces

# Soft shadows like macOS menus: (blur, y offset, opacity).
SHADOWS = {"menu": (22, 8, 0.30), "tip": (12, 4, 0.22)}

STYLE = """<style id="current-color-scheme" type="text/css">
.ColorScheme-Background { color:#eff0f1; }
.ColorScheme-Text { color:#232629; }
</style>"""


def f(v):
    return f"{v:.3f}".rstrip("0").rstrip(".")


class Svg:
    def __init__(self):
        self.parts = []
        self.defs = []
        self.y = 0  # pieces are laid out in rows, one frame per row

    def add(self, s):
        self.parts.append(s)

    def text(self, w, h):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
                f"{STYLE}\n<defs>\n" + "\n".join(self.defs) + "\n</defs>\n" + "\n".join(self.parts) + "\n</svg>\n")


def corner_path(x, y, r, corner, inset=0.0):
    """Quarter disc filling the corner box at (x, y), size r; inset shrinks the radius (for hairlines)."""
    rr = r - inset
    cx = x + (r if corner in ("topleft", "bottomleft") else 0)
    cy = y + (r if corner in ("topleft", "topright") else 0)
    sx = -1 if corner in ("topleft", "bottomleft") else 1
    sy = -1 if corner in ("topleft", "topright") else 1
    a = (cx + sx * rr, cy)
    b = (cx, cy + sy * rr)
    sweep = 1 if (sx * sy) > 0 else 0
    return f"M {f(cx)} {f(cy)} L {f(a[0])} {f(a[1])} A {f(rr)} {f(rr)} 0 0 {sweep} {f(b[0])} {f(b[1])} Z"


def ring_path(x, y, r, corner, width):
    """The hairline along a corner arc: a quarter ring of the given width."""
    cx = x + (r if corner in ("topleft", "bottomleft") else 0)
    cy = y + (r if corner in ("topleft", "topright") else 0)
    sx = -1 if corner in ("topleft", "bottomleft") else 1
    sy = -1 if corner in ("topleft", "topright") else 1
    sweep = 1 if (sx * sy) > 0 else 0
    ro, ri = r, r - width
    return (f"M {f(cx + sx * ro)} {f(cy)} A {f(ro)} {f(ro)} 0 0 {sweep} {f(cx)} {f(cy + sy * ro)} "
            f"L {f(cx)} {f(cy + sy * ri)} A {f(ri)} {f(ri)} 0 0 {1 - sweep} {f(cx + sx * ri)} {f(cy)} Z")


def nine(svg, prefix, r, opacity, edge, edges=("top", "bottom", "left", "right")):
    """Adds the nine pieces of one frame. r == 0 gives square corners (a 1px corner box)."""
    c = max(r, 1)
    y0 = svg.y
    pos = {"topleft": (0, 0), "top": (c, 0), "topright": (c + CENTRE, 0),
           "left": (0, c), "center": (c, c), "right": (c + CENTRE, c),
           "bottomleft": (0, c + CENTRE), "bottom": (c, c + CENTRE), "bottomright": (c + CENTRE, c + CENTRE)}
    size = {"topleft": (c, c), "top": (CENTRE, c), "topright": (c, c), "left": (c, CENTRE), "center": (CENTRE, CENTRE),
            "right": (c, CENTRE), "bottomleft": (c, c), "bottom": (CENTRE, c), "bottomright": (c, c)}
    tint = f'class="ColorScheme-Background" fill="currentColor" fill-opacity="{f(opacity)}"'
    line = f'class="ColorScheme-Text" fill="currentColor" fill-opacity="{f(EDGE_OPACITY)}"'
    for name, (px, py) in pos.items():
        x, y = px, py + y0
        w, h = size[name]
        pid = f"{prefix}{name}"
        body = []
        if name in ("topleft", "topright", "bottomleft", "bottomright") and r > 0:
            body.append(f'<path {tint} d="{corner_path(x, y, r, name)}"/>')
            if edge:
                body.append(f'<path {line} d="{ring_path(x, y, r, name, 1)}"/>')
        else:
            body.append(f'<rect {tint} x="{x}" y="{y}" width="{w}" height="{h}"/>')
            if edge:
                hair = {"top": (x, y, w, 1), "bottom": (x, y + h - 1, w, 1),
                        "left": (x, y, 1, h), "right": (x + w - 1, y, 1, h)}
                for side in ("top", "bottom", "left", "right"):
                    if side in edges and (side in name or (r == 0 and name.endswith(side))):
                        hx, hy, hw, hh = hair[side]
                        body.append(f'<rect {line} x="{hx}" y="{hy}" width="{hw}" height="{hh}"/>')
        # An invisible rect pins each element's bounds to exactly its box.
        body.insert(0, f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="none" stroke="none" opacity="0"/>')
        svg.add(f'<g id="{pid}">' + "".join(body) + "</g>")
    svg.y += 2 * c + CENTRE + 4


def mask(svg, prefix, r):
    """The glass shape: same pieces, fully opaque, no hairline."""
    nine(svg, prefix, r, 1.0, False)


def hints(svg, prefix, margins):
    top, bottom, left, right = margins
    y = svg.y
    for name, (w, h) in {"top-margin": (1, top), "bottom-margin": (1, bottom),
                         "left-margin": (left, 1), "right-margin": (right, 1)}.items():
        svg.add(f'<rect id="{prefix}hint-{name}" x="{len(svg.parts) % 40 * 2}" y="{y}" width="{w}" height="{h}" fill="none"/>')
    svg.y += max(margins) + 4


def shadow(svg, r, kind):
    """Shadow tiles for the window behind the frame (used by Plasma's dialog shadows)."""
    blur, offset, alpha = SHADOWS[kind]
    t = blur + r  # tile size: the blur outside plus the corner radius under the window
    y0 = svg.y
    gid = f"sh{kind}"
    stops = "".join(f'<stop offset="{f(o)}" stop-color="#000" stop-opacity="{f(alpha * a)}"/>'
                    for o, a in ((0, 1), (0.35, 0.55), (0.7, 0.15), (1, 0)))
    # Corner gradient centred where the window's rounded corner would be.
    pos = {"topleft": (0, 0), "top": (t, 0), "topright": (t + 1, 0),
           "left": (0, t), "right": (t + 1, t), "bottomleft": (0, t + 1), "bottom": (t, t + 1), "bottomright": (t + 1, t + 1)}
    for name, (px, py) in pos.items():
        x, y = px, py + y0
        if name in ("top", "bottom"):
            w, h = 1, t
            vertical = True
        elif name in ("left", "right"):
            w, h = t, 1
            vertical = False
        else:
            w, h = t, t
        if name in ("topleft", "topright", "bottomleft", "bottomright"):
            cx = x + (t if "left" in name else 0)
            cy = y + (t if "top" in name else 0)
            svg.defs.append(f'<radialGradient id="{gid}{name}" gradientUnits="userSpaceOnUse" cx="{cx}" cy="{cy}" '
                            f'r="{t}" fx="{cx}" fy="{cy}"><stop offset="{f(r / t)}" stop-color="#000" '
                            f'stop-opacity="{f(alpha)}"/>{stops.replace("offset=\"0\"", "offset=\"" + f(r / t) + "\"", 1)}'
                            f'</radialGradient>')
        else:
            if vertical:
                x1, y1, x2, y2 = (x, y + t, x, y) if name == "top" else (x, y, x, y + t)
            else:
                x1, y1, x2, y2 = (x + t, y, x, y) if name == "left" else (x, y, x + t, y)
            svg.defs.append(f'<linearGradient id="{gid}{name}" gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}" '
                            f'x2="{x2}" y2="{y2}">{stops}</linearGradient>')
        svg.add(f'<rect id="shadow-{name}" x="{x}" y="{y}" width="{w}" height="{h}" fill="url(#{gid}{name})"/>')
    svg.y += 2 * t + 6
    # How far the shadow reaches past each edge of the window; it falls a little lower than it rises.
    y = svg.y
    for name, (w, h) in {"top-margin": (1, max(1, blur - offset)), "bottom-margin": (1, blur + offset),
                         "left-margin": (blur, 1), "right-margin": (blur, 1)}.items():
        svg.add(f'<rect id="shadow-hint-{name}" x="0" y="{y}" width="{w}" height="{h}" fill="none"/>')
        y += h + 2
    svg.y = y + 4


def build(radius, opacity, margin, shadow_kind, square_edges=None):
    svg = Svg()
    edges = square_edges or ("top", "bottom", "left", "right")
    nine(svg, "", radius, opacity, True, edges)
    hints(svg, "", (margin, margin, margin, margin))
    mask(svg, "mask-", radius)
    if shadow_kind:
        shadow(svg, radius, shadow_kind)
    svg.add('<rect id="hint-stretch-borders" x="0" y="0" width="1" height="1" fill="none"/>')
    width = 2 * max(radius, 1) + CENTRE + 2 * (SHADOWS.get(shadow_kind, (0, 0, 0))[0] + radius) + 8
    return svg.text(max(width, 80), svg.y + 4)


def main():
    root = os.path.join(sys.argv[1] if len(sys.argv) > 1 else "system_files", "usr/share/plasma/desktoptheme/vanguard")
    for name, (radius, see_through, solid, margin, shadow_kind) in FRAMES.items():
        # The menu bar is a strip along the top edge: only its bottom hairline shows.
        edges = ("bottom",) if name == "widgets/panel-background" else None
        for sub, opacity in (("translucent", see_through), ("", solid)):
            path = os.path.join(root, sub, name + ".svg")
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as out:
                out.write(build(radius, opacity, margin, shadow_kind, edges))
    print("plasma style written to", root)


if __name__ == "__main__":
    main()
