#!/usr/bin/env python3
"""Generates the Vanguard Plasma style: the shapes behind menus, popups, tooltips and the menu bar.

    python3 branding/plasma_style.py [system_files]

Plasma draws these as nine-slice frames (corners, edges, centre) from SVG elements with fixed ids.
Each frame here is a tinted rounded rectangle with a hairline edge; Vanguard Glass (KWin) draws the
blur, refraction and lit rim behind it, using the "mask-" elements as the glass shape. "translucent/"
is used while glass is on; the files beside it are the solid versions for when glass is off.
Colours come from the active colour scheme, so one set of files serves light and dark.
"""
import math
import os
import sys

# name: (corner radius, tint opacity translucent, tint opacity solid, content margin, shadow)
FRAMES = {
    "dialogs/background": (14, 0.55, 0.98, 8, "menu"),
    "widgets/tooltip": (10, 0.66, 0.98, 6, "tip"),
    "widgets/panel-background": (0, 0, 0.97, 2, None),  # see-through: the menu bar is words over the wallpaper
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

    def text(self, w, h, style=STYLE):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">\n'
                f"{style}\n<defs>\n" + "\n".join(self.defs) + "\n</defs>\n" + "\n".join(self.parts) + "\n</svg>\n")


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


def nine(svg, prefix, r, opacity, edge, edges=("top", "bottom", "left", "right"), edge_opacity=EDGE_OPACITY):
    """Adds the nine pieces of one frame. r == 0 gives square corners (a 1px corner box)."""
    c = max(r, 1)
    y0 = svg.y
    pos = {"topleft": (0, 0), "top": (c, 0), "topright": (c + CENTRE, 0),
           "left": (0, c), "center": (c, c), "right": (c + CENTRE, c),
           "bottomleft": (0, c + CENTRE), "bottom": (c, c + CENTRE), "bottomright": (c + CENTRE, c + CENTRE)}
    size = {"topleft": (c, c), "top": (CENTRE, c), "topright": (c, c), "left": (c, CENTRE), "center": (CENTRE, CENTRE),
            "right": (c, CENTRE), "bottomleft": (c, c), "bottom": (CENTRE, c), "bottomright": (c, c)}
    tint = f'class="ColorScheme-Background" fill="currentColor" fill-opacity="{f(opacity)}"'
    line = f'class="ColorScheme-Text" fill="currentColor" fill-opacity="{f(edge_opacity)}"'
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
        # A margin of 0 is written as a hair, as Breeze does: Plasma ignores empty hints.
        svg.add(f'<rect id="{prefix}hint-{name}" x="{len(svg.parts) % 40 * 2}" y="{y}" '
                f'width="{f(w) if w else "0.001"}" height="{f(h) if h else "0.001"}" fill="none"/>')
    svg.y += max(margins) + 4


def layered(svg, prefix, r, layers):
    """The nine pieces of a frame with corner radius r, drawn from layers, bottom first:
    ("fill", colour class, opacity) fills the whole shape; ("ring", colour class, opacity, width)
    is a line of that width along the outer edge."""
    c = max(r, 1)
    y0 = svg.y
    pos = {"topleft": (0, 0), "top": (c, 0), "topright": (c + CENTRE, 0),
           "left": (0, c), "center": (c, c), "right": (c + CENTRE, c),
           "bottomleft": (0, c + CENTRE), "bottom": (c, c + CENTRE), "bottomright": (c + CENTRE, c + CENTRE)}
    size = {"topleft": (c, c), "top": (CENTRE, c), "topright": (c, c), "left": (c, CENTRE), "center": (CENTRE, CENTRE),
            "right": (c, CENTRE), "bottomleft": (c, c), "bottom": (CENTRE, c), "bottomright": (c, c)}
    for name, (px, py) in pos.items():
        x, y = px, py + y0
        w, h = size[name]
        body = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="none" stroke="none" opacity="0"/>']
        for layer in layers:
            kind, cls, opacity = layer[:3]
            paint = f'class="{cls}" fill="currentColor" fill-opacity="{f(opacity)}"'
            corner = name in ("topleft", "topright", "bottomleft", "bottomright")
            if kind == "fill":
                if corner and r > 0:
                    body.append(f'<path {paint} d="{corner_path(x, y, r, name)}"/>')
                else:
                    body.append(f'<rect {paint} x="{x}" y="{y}" width="{w}" height="{h}"/>')
            elif name != "center":
                width = layer[3]
                if corner and r > 0:
                    body.append(f'<path {paint} d="{ring_path(x, y, r, name, width)}"/>')
                else:
                    for side, strip in {"top": (x, y, w, width), "bottom": (x, y + h - width, w, width),
                                        "left": (x, y, width, h), "right": (x + w - width, y, width, h)}.items():
                        if side in name:
                            sx, sy, sw, sh = strip
                            body.append(f'<rect {paint} x="{f(sx)}" y="{f(sy)}" width="{f(sw)}" height="{f(sh)}"/>')
        svg.add(f'<g id="{prefix}{name}">' + "".join(body) + "</g>")
    svg.y += 2 * c + CENTRE + 4


def clip(poly, x0, y0, x1, y1):
    """Clips a polygon to the box (x0, y0)-(x1, y1) (Sutherland-Hodgman)."""
    def cut(points, inside, cross):
        out = []
        for i, cur in enumerate(points):
            prev = points[i - 1]
            if inside(cur):
                if not inside(prev):
                    out.append(cross(prev, cur))
                out.append(cur)
            elif inside(prev):
                out.append(cross(prev, cur))
        return out

    def at_x(x):
        return lambda a, b: (x, a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]))

    def at_y(y):
        return lambda a, b: (a[0] + (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]), y)

    for inside, cross in ((lambda q: q[0] >= x0, at_x(x0)), (lambda q: q[0] <= x1, at_x(x1)),
                          (lambda q: q[1] >= y0, at_y(y0)), (lambda q: q[1] <= y1, at_y(y1))):
        poly = cut(poly, inside, cross) if poly else poly
    return poly


def shadow(svg, r, kind):
    """Shadow tiles for the window behind the frame (used by Plasma's dialog shadows).

    The shadow is the window's shape moved down by the offset and blurred. Its tiles reach r
    under the window (so the rounded corners are covered), but the frames are see-through, so
    every part that lies under the window itself is cut out: the shadow only shows outside it.
    """
    blur, offset, alpha = SHADOWS[kind]
    t = blur + r  # tile size: the blur outside plus the corner radius under the window
    y0 = svg.y
    gid = f"sh{kind}"
    falloff = ((0, 1), (0.35, 0.55), (0.7, 0.15), (1, 0))

    def stops(start):
        """The falloff, starting at `start` (0..1) along the gradient; full strength before it."""
        return "".join(f'<stop offset="{f(start + o * (1 - start))}" stop-color="#000" stop-opacity="{f(alpha * a)}"/>'
                       for o, a in falloff)

    # Window distance under each edge tile, from the tile's inner end: the shadow's own edge is r
    # in, the window's edge lies `offset` higher than the shadow's.
    under = {"left": r, "right": r, "top": r + offset, "bottom": r - offset}
    # The bottom corners are `offset` taller, so they start exactly where the window's own lower
    # corner starts to curve; the stretched side pieces then only ever lie beside a straight edge.
    pos = {"topleft": (0, 0), "top": (t, 0), "topright": (t + 1, 0),
           "left": (0, t), "right": (t + 1, t), "bottomleft": (0, t + 1), "bottom": (t, t + 1), "bottomright": (t + 1, t + 1)}
    for name, (px, py) in pos.items():
        x, y = px, py + y0
        if name in ("top", "bottom"):
            w, h = 1, t
        elif name in ("left", "right"):
            w, h = t, 1
        elif name.startswith("bottom"):
            w, h = t, t + offset
        else:
            w, h = t, t
        pin = f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="none" stroke="none" opacity="0"/>'
        if name in ("topleft", "topright", "bottomleft", "bottomright"):
            ox = -1 if "left" in name else 1   # outwards, away from the window
            oy = -1 if "top" in name else 1
            icx = x + (t if ox < 0 else 0)     # centre of the shadow's rounded corner
            icy = y + (t if oy < 0 else offset)
            svg.defs.append(f'<radialGradient id="{gid}{name}" gradientUnits="userSpaceOnUse" cx="{icx}" cy="{icy}" '
                            f'r="{t}" fx="{icx}" fy="{icy}">{stops(r / t)}</radialGradient>')
            # The window's corner: the same circle, `offset` higher; cut it out of the tile.
            wcx, wcy = icx, icy - offset
            big = 4 * t
            local = [(-big, -big), (r, -big), (r, 0)]
            local += [(r * math.cos(a * math.pi / 48), r * math.sin(a * math.pi / 48)) for a in range(1, 24)]
            local += [(0, r), (-big, r)]
            window = clip([(wcx + u * ox, wcy + v * oy) for u, v in local], x, y, x + w, y + h)
            d = f"M{x},{y}H{x + w}V{y + h}H{x}Z"
            if len(window) >= 3:
                d += "M" + "L".join(f"{f(px_)},{f(py_)}" for px_, py_ in window) + "Z"
            body = f'<path fill-rule="evenodd" fill="url(#{gid}{name})" d="{d}"/>'
        else:
            depth = max(0, under[name])
            if name == "left":
                x1, y1, x2, y2 = x + t - r, y, x, y
                vis = (x, y, t - depth, h)
            elif name == "right":
                x1, y1, x2, y2 = x + r, y, x + t, y
                vis = (x + depth, y, t - depth, h)
            elif name == "top":
                x1, y1, x2, y2 = x, y + t - r, x, y
                vis = (x, y, w, t - depth)
            else:
                x1, y1, x2, y2 = x, y + r, x, y + t
                vis = (x, y + depth, w, t - depth)
            svg.defs.append(f'<linearGradient id="{gid}{name}" gradientUnits="userSpaceOnUse" x1="{x1}" y1="{y1}" '
                            f'x2="{x2}" y2="{y2}">{stops(0)}</linearGradient>')
            vx, vy, vw, vh = vis
            body = f'<rect x="{vx}" y="{vy}" width="{vw}" height="{vh}" fill="url(#{gid}{name})"/>' if vw > 0 and vh > 0 else ""
        svg.add(f'<g id="shadow-{name}">{pin}{body}</g>')
    svg.y += 2 * t + offset + 6
    # How far the shadow reaches past each edge of the window; it falls a little lower than it rises.
    y = svg.y
    for name, (w, h) in {"top-margin": (1, max(1, blur - offset)), "bottom-margin": (1, blur + offset),
                         "left-margin": (blur, 1), "right-margin": (blur, 1)}.items():
        svg.add(f'<rect id="shadow-hint-{name}" x="0" y="{y}" width="{w}" height="{h}" fill="none"/>')
        y += h + 2
    svg.y = y + 4


def build(radius, opacity, margin, shadow_kind, square_edges=None, edge_opacity=EDGE_OPACITY):
    svg = Svg()
    edges = square_edges or ("top", "bottom", "left", "right")
    nine(svg, "", radius, opacity, True, edges, edge_opacity)
    hints(svg, "", (margin, margin, margin, margin))
    mask(svg, "mask-", radius)
    if shadow_kind:
        shadow(svg, radius, shadow_kind)
    svg.add('<rect id="hint-stretch-borders" x="0" y="0" width="1" height="1" fill="none"/>')
    width = 2 * max(radius, 1) + CENTRE + 2 * (SHADOWS.get(shadow_kind, (0, 0, 0))[0] + radius) + 8
    return svg.text(max(width, 80), svg.y + 4)


def pill(svg, prefix, r, inset, opacity):
    """A highlight capsule for menu titles: rounded ends of radius r, inset from the top and the
    bottom of the frame, filled with the text colour (the menu bar's black or white)."""
    y0 = svg.y
    row = inset + r  # height of the top and bottom rows
    pos = {"topleft": (0, 0), "top": (r, 0), "topright": (r + CENTRE, 0),
           "left": (0, row), "center": (r, row), "right": (r + CENTRE, row),
           "bottomleft": (0, row + CENTRE), "bottom": (r, row + CENTRE), "bottomright": (r + CENTRE, row + CENTRE)}
    size = {"topleft": (r, row), "top": (CENTRE, row), "topright": (r, row), "left": (r, CENTRE), "center": (CENTRE, CENTRE),
            "right": (r, CENTRE), "bottomleft": (r, row), "bottom": (CENTRE, row), "bottomright": (r, row)}
    fill = f'class="ColorScheme-Text" fill="currentColor" fill-opacity="{f(opacity)}"'
    for name, (px, py) in pos.items():
        x, y = px, py + y0
        w, h = size[name]
        body = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="none" stroke="none" opacity="0"/>']
        if opacity > 0:
            # The capsule sits `inset` below the top of the top row and above the bottom of the bottom row.
            top = y + inset if name.startswith("top") else y
            height = r if name.startswith(("top", "bottom")) else h
            if name in ("topleft", "topright", "bottomleft", "bottomright"):
                body.append(f'<path {fill} d="{corner_path(x, top, r, name)}"/>')
            else:
                body.append(f'<rect {fill} x="{x}" y="{top}" width="{w}" height="{height}"/>')
        svg.add(f'<g id="{prefix}{name}">' + "".join(body) + "</g>")
    svg.y += 2 * row + CENTRE + 4


def menubar_item():
    """widgets/menubaritem: behind an app's menu titles in the menu bar. Nothing at rest, a faint
    capsule on hover and a stronger one while the menu is open, like the Vanguard menu titles
    and the symbols on the right; Plasma's default is a square box in the accent colour."""
    svg = Svg()
    for prefix, opacity in (("normal", 0), ("hover", 0.10), ("pressed", 0.20)):
        pill(svg, prefix + "-", 12, 3, opacity)
        hints(svg, prefix + "-", (8, 8, 8, 8))  # the same room around each title as Breeze gives
    return svg.text(80, svg.y + 4)


def tab_bar():
    """widgets/tabbar: Plasma marks a menu bar item whose popup is open with "north-active-tab"
    (a line under it, from Breeze). Vanguard's menu bar items draw their own capsule while open,
    and the Vanguard menu belongs to the logo, app name and menu titles together, so along the
    top edge the mark is empty. The other edges (and tabs) get a capsule."""
    svg = Svg()
    for prefix, opacity, margins in (("north-active-tab", 0, (10, 10, 6, 6)), ("south-active-tab", 0.20, (10, 10, 6, 6)),
                                     ("east-active-tab", 0.20, (5, 5, 8, 4)), ("west-active-tab", 0.20, (5, 5, 4, 8))):
        pill(svg, prefix + "-", 12, 3, opacity)
        hints(svg, prefix + "-", margins)
    return svg.text(80, svg.y + 4)


# Buttons and text fields, which Breeze draws as opaque white boxes: on glass, Vanguard's are
# see-through and rounded like a Mac's, with a hairline edge and a ring in the accent colour
# for keyboard focus (2 px outside the button, like a Mac's focus ring).
FOCUS_STYLE = STYLE.replace("</style>", ".ColorScheme-Highlight { color:#3daee9; }\n</style>")
BUTTON_RADIUS = 12  # nearly a capsule at a button's height
FIELD_RADIUS = 9


def button():
    """widgets/button: push buttons ("normal", "pressed", with "hover" and "focus" drawn over
    them) and the hover, pressed and focus states of flat tool buttons. Margins as Breeze's, so
    nothing changes size."""
    svg = Svg()
    r = BUTTON_RADIUS
    face = [("fill", "ColorScheme-Background", 0.62), ("ring", "ColorScheme-Text", 0.10, 1)]
    for prefix, radius, layers, margin in (
            ("normal-", r, face, 6),
            ("pressed-", r, face[:1] + [("fill", "ColorScheme-Text", 0.12), ("ring", "ColorScheme-Text", 0.14, 1)], 6),
            ("hover-", r, [("fill", "ColorScheme-Text", 0.05)], 0),
            ("focus-", r + 2, [("ring", "ColorScheme-Highlight", 0.9, 2)], 2),
            ("shadow-", r, [], 0),
            ("toolbutton-hover-", r, [("fill", "ColorScheme-Text", 0.08)], 4),
            ("toolbutton-pressed-", r, [("fill", "ColorScheme-Text", 0.15)], 4),
            ("toolbutton-focus-", r + 2, [("ring", "ColorScheme-Highlight", 0.9, 2)], 2)):
        layered(svg, prefix, radius, layers)
        hints(svg, prefix, (margin,) * 4)
    layered(svg, "mask-normal-", r, [("fill", "ColorScheme-Text", 1.0)])
    return svg.text(80, svg.y + 4, FOCUS_STYLE)


def lineedit():
    """widgets/lineedit: text and search fields. A see-through rounded field with a hairline
    edge, a stronger edge on hover and the accent colour along it while typing."""
    svg = Svg()
    r = FIELD_RADIUS
    for prefix, layers, margin in (
            ("base-", [("fill", "ColorScheme-Background", 0.62), ("ring", "ColorScheme-Text", 0.12, 1)], 6),
            ("hover-", [("ring", "ColorScheme-Text", 0.24, 1)], 0),
            ("focus-", [("ring", "ColorScheme-Highlight", 0.75, 1.5)], 0)):
        layered(svg, prefix, r, layers)
        hints(svg, prefix, (margin,) * 4)
    # The focus edge is drawn over the field, not under it.
    svg.add(f'<rect id="hint-focus-over-base" x="0" y="{svg.y}" width="1" height="1" fill="none"/>')
    return svg.text(80, svg.y + 6, FOCUS_STYLE)


def main():
    root = os.path.join(sys.argv[1] if len(sys.argv) > 1 else "system_files", "usr/share/plasma/desktoptheme/vanguard")
    for name, (radius, see_through, solid, margin, shadow_kind) in FRAMES.items():
        # The menu bar is a strip along the top edge: only its bottom hairline shows.
        edges = ("bottom",) if name == "widgets/panel-background" else None
        for sub, opacity in (("translucent", see_through), ("", solid)):
            path = os.path.join(root, sub, name + ".svg")
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w") as out:
                # Over glass the lit rim Vanguard Glass draws is the edge, so no hairline there.
                out.write(build(radius, opacity, margin, shadow_kind, edges, 0 if sub else EDGE_OPACITY))
    with open(os.path.join(root, "widgets/menubaritem.svg"), "w") as out:
        out.write(menubar_item())
    with open(os.path.join(root, "widgets/tabbar.svg"), "w") as out:
        out.write(tab_bar())
    with open(os.path.join(root, "widgets/button.svg"), "w") as out:
        out.write(button())
    with open(os.path.join(root, "widgets/lineedit.svg"), "w") as out:
        out.write(lineedit())
    print("plasma style written to", root)


if __name__ == "__main__":
    main()
