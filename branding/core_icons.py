#!/usr/bin/python3
"""Hand-made Airly icons for the core apps, in Liquid Glass: a squircle tile with light pooling
at the top and a lit rim, and art built from layered glass pieces, each with its own sheen, rim
and soft shadow (icons.py: FINISH_DEFS, Glass). Original drawings.

Writes system_files/usr/share/icons/Airly-Tiles/scalable/apps/*.svg (plus a copy of Launchpad in
hicolor, for other icon themes). The image build tiles every other Papirus icon around these, and
they take the place of MacTahoe's icons of the same name in Airly.

Each icon also comes in three more looks, like the Mac's:
  - Dark: a near-black tile, the art in the icon's own colour. The image build puts these in
    Airly Dark (from system_files/usr/share/airly/icons/dark), so the dark look has them.
  - Tinted: the tile in the accent colour, the art in white glass (Airly Tinted).
  - Tinted, dark: a near-black tile, the art in the accent colour (Airly Tinted Dark).
  - Clear: a tile of see-through glass, the art in light greys (Airly Clear; Airly Clear Dark
    has a smoky tile). The dock and Launchpad turn every other app's icon grey too.
The tinted ones use KDE's colour-scheme classes (ColorScheme-Highlight), so they follow the
accent colour, also when it follows the wallpaper, without being drawn again.

    core_icons.py            write the icons
    core_icons.py --sheet F  also write a preview sheet to F (Qt 6's SVG renderer if found, else rsvg)
"""
import math
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "build_files"))
from icons import (BODY, BODY_X, BODY_Y, CANVAS, FINISH_DEFS, TILE, Glass, finish_light,  # noqa: E402
                   finish_over, finish_under)

OUT = ROOT / "system_files/usr/share/icons/Airly-Tiles/scalable/apps"
VARIANTS = {
    "dark": ROOT / "system_files/usr/share/airly/icons/dark",
    "tinted": ROOT / "system_files/usr/share/icons/Airly-Tinted/apps/scalable",
    "tinted-dark": ROOT / "system_files/usr/share/icons/Airly-Tinted-Dark/apps/scalable",
    "clear": ROOT / "system_files/usr/share/icons/Airly-Clear/apps/scalable",
    "clear-dark": ROOT / "system_files/usr/share/icons/Airly-Clear-Dark/apps/scalable",
}
HICOLOR = ROOT / "system_files/usr/share/icons/hicolor/scalable/apps"
CX = CANVAS / 2
CY = BODY_Y + BODY / 2


def icon(top: str, bottom: str, art: str, defs: str = "") -> str:
    """A glass tile: a vertical gradient from `top` to `bottom`, the shared finish, and the art."""
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">
  <defs>
    <linearGradient id="face" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{top}"/>
      <stop offset="1" stop-color="{bottom}"/>
    </linearGradient>
    {FINISH_DEFS}
    {defs}
  </defs>
  {finish_under()}
  <path d="{TILE}" fill="url(#face)"/>
  {finish_light()}
  {art}
  {finish_over()}
</svg>
'''


# Shapes, as path data, for glass pieces.
def rounded(x: float, y: float, w: float, h: float, r: float) -> str:
    r = min(r, w / 2, h / 2)
    return (f"M{x + r:.2f},{y:.2f} H{x + w - r:.2f} A{r:.2f},{r:.2f} 0 0 1 {x + w:.2f},{y + r:.2f} "
            f"V{y + h - r:.2f} A{r:.2f},{r:.2f} 0 0 1 {x + w - r:.2f},{y + h:.2f} H{x + r:.2f} "
            f"A{r:.2f},{r:.2f} 0 0 1 {x:.2f},{y + h - r:.2f} V{y + r:.2f} A{r:.2f},{r:.2f} 0 0 1 {x + r:.2f},{y:.2f} Z")


def circle(cx: float, cy: float, r: float) -> str:
    return f"M{cx + r:.2f},{cy:.2f} A{r:.2f},{r:.2f} 0 1 0 {cx - r:.2f},{cy:.2f} A{r:.2f},{r:.2f} 0 1 0 {cx + r:.2f},{cy:.2f} Z"


def polygon(points) -> str:
    return "M" + " L".join(f"{x:.2f},{y:.2f}" for x, y in points) + " Z"


def stroke_outline(points, width: float) -> str:
    """A polyline of the given width as a closed outline with mitred joins (for chevrons)."""
    half = width / 2
    left, right = [], []
    n = len(points)
    for i, (x, y) in enumerate(points):
        if i == 0:
            dx, dy = points[1][0] - x, points[1][1] - y
        elif i == n - 1:
            dx, dy = x - points[i - 1][0], y - points[i - 1][1]
        else:
            ax, ay = x - points[i - 1][0], y - points[i - 1][1]
            bx, by = points[i + 1][0] - x, points[i + 1][1] - y
            la, lb = math.hypot(ax, ay), math.hypot(bx, by)
            dx, dy = ax / la + bx / lb, ay / la + by / lb
        length = math.hypot(dx, dy)
        nx, ny = -dy / length, dx / length
        scale = 1.0
        if 0 < i < n - 1:
            ax, ay = x - points[i - 1][0], y - points[i - 1][1]
            la = math.hypot(ax, ay)
            scale = 1 / max(0.35, abs(nx * (-ay / la) + ny * (ax / la)))
        left.append((x + nx * half * scale, y + ny * half * scale))
        right.append((x - nx * half * scale, y - ny * half * scale))
    return polygon(left + right[::-1])


def files() -> str:
    """A folder of two glass panels: the back one, with its tab, clearer; the front one frosted."""
    g = Glass()
    x, y, w, h = CX - 18, CY - 13, 36, 27
    back = (f"M{x},{y + 4} Q{x},{y} {x + 4},{y} H{x + 11} Q{x + 13},{y} {x + 14.4},{y + 1.6} L{x + 16},{y + 3.4} "
            f"H{x + w - 4} Q{x + w},{y + 3.4} {x + w},{y + 7.4} V{y + h - 4} Q{x + w},{y + h} {x + w - 4},{y + h} "
            f"H{x + 4} Q{x},{y + h} {x},{y + h - 4} Z")
    art = (g.piece(back, alpha=0.5, shadow=0.6, sheen=0.3)
           + g.piece(rounded(x - 1, y + 8.5, w + 2, h - 8.5, 4.2), alpha=0.95)
           + g.piece(rounded(CX - 7, y + 15, 14, 2.4, 1.2), color="#2f74ee", alpha=0.55, shadow=0, sheen=0, rim=0,
                     glow=0))
    return icon("#86CCFF", "#2A72EC", art, "".join(g.defs))


def gear_points(cx, cy, teeth, outer, inner, spread=0.3):
    points = []
    for i in range(teeth * 2):
        r = outer if i % 2 == 0 else inner
        for half in (-1, 1):
            a = (i + half * spread) * math.pi / teeth - math.pi / 2
            points.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return points


def settings() -> str:
    """A frosted glass gear around a blue glass lens."""
    g = Glass()
    gear = polygon(gear_points(CX, CY, 12, 19, 15.2)) + " " + circle(CX, CY, 8.6)
    art = (g.piece(gear, alpha=0.95, evenodd=True)
           + g.piece(circle(CX, CY, 11.2) + " " + circle(CX, CY, 8.6), alpha=0.5, shadow=0, sheen=0.2, evenodd=True)
           + g.piece(circle(CX, CY, 6.4), color="#3A8DFF", alpha=0.92, shadow=0.8, sheen=0.55))
    return icon("#D5D9E0", "#7C828C", art, "".join(g.defs))


def terminal() -> str:
    """A pane of dark glass with a prompt and cursor glowing in mint glass."""
    g = Glass()
    pane = rounded(CX - 19, CY - 15, 38, 30, 6)
    x, y = CX - 11.5, CY - 6
    chevron = stroke_outline([(x, y), (x + 7, y + 5.6), (x, y + 11.2)], 3.2)
    art = (g.piece(pane, alpha=0.08, shadow=0.5, sheen=0.16, rim=0.55, glow=0.22)
           + g.piece(chevron, color="#6CF2B8", alpha=0.95, shadow=0.7, sheen=0.5, glow=0.3)
           + g.piece(rounded(x + 10, y + 8.4, 11, 3.2, 1.6), color="#6CF2B8", alpha=0.85, shadow=0.7, sheen=0.5,
                     glow=0.3))
    return icon("#474B54", "#121418", art, "".join(g.defs))


def app_store() -> str:
    """A frosted glass bag with a handle and a blue arrow: get apps."""
    g = Glass()
    top, bottom, h = 24, 30, 22
    y = CY - 8
    body = (f"M{CX - top / 2},{y} H{CX + top / 2} L{CX + bottom / 2 - 1},{y + h - 3} "
            f"Q{CX + bottom / 2 - 0.6},{y + h} {CX + bottom / 2 - 3.6},{y + h} H{CX - bottom / 2 + 3.6} "
            f"Q{CX - bottom / 2 + 0.6},{y + h} {CX - bottom / 2 + 1},{y + h - 3} Z")
    r, t = 6.6, 2.6
    handle = (f"M{CX - r - t / 2},{y + 1} A{r + t / 2},{r + t / 2} 0 0 1 {CX + r + t / 2},{y + 1} "
              f"H{CX + r - t / 2} A{r - t / 2},{r - t / 2} 0 0 0 {CX - r + t / 2},{y + 1} Z")
    arrow = polygon([(CX - 1.5, y + 5.5), (CX + 1.5, y + 5.5), (CX + 1.5, y + 12.5), (CX + 5, y + 12.5),
                     (CX, y + 18), (CX - 5, y + 12.5), (CX - 1.5, y + 12.5)])
    art = (g.piece(handle, alpha=0.9, sheen=0.3)
           + g.piece(body, alpha=0.95)
           + g.piece(arrow, color="#2A6CEB", alpha=0.95, shadow=0.4, sheen=0.35, rim=0.5, glow=0))
    return icon("#6BD6FF", "#1F5DF0", art, "".join(g.defs))


def trash(full: bool) -> str:
    """A bin of clear glass with frosted ribs and a frosted lid; paper shows through when full."""
    g = Glass()
    x, y, w, h = CX - 12, CY - 8, 24, 25
    body = (f"M{x},{y} H{x + w} L{x + w - 2},{y + h - 2} Q{x + w - 2.2},{y + h} {x + w - 4.2},{y + h} "
            f"H{x + 4.2} Q{x + 2.2},{y + h} {x + 2},{y + h - 2} Z")
    paper = ""
    if full:
        paper = (g.piece(polygon([(CX - 9, y + 2), (CX - 6.5, y - 12), (CX + 3, y - 10.5), (CX + 1, y + 2)]),
                         alpha=0.97, shadow=0.6)
                 + g.piece(polygon([(CX - 1, y + 2), (CX + 3.5, y - 9), (CX + 10, y - 6), (CX + 7, y + 2)]),
                           color="#E4E9F1", alpha=0.97, shadow=0.6))
    ribs = "".join(g.piece(rounded(CX + dx - 1, y + 5, 2, h - 10, 1), color="#6F7885", alpha=0.45, shadow=0,
                           sheen=0, rim=0, glow=0) for dx in (-5.5, 0, 5.5))
    art = (paper
           + g.piece(body, color="#9AA6B6", alpha=0.32, shadow=0.7, sheen=0.35, rim=1.0)
           + ribs
           + g.piece(rounded(x - 2.5, y - 4, w + 5, 4.2, 2.1), color="#A9B1BC", alpha=0.95, shadow=0.8))
    return icon("#FAFBFC", "#D3D8DF", art, "".join(g.defs))


def launchpad() -> str:
    """Nine glass tiles, frosted more towards the upper left."""
    g = Glass()
    tiles = []
    for row in range(3):
        for col in range(3):
            alpha = 0.95 - 0.1 * (row + col) / 2
            tiles.append(g.piece(rounded(CX - 17 + col * 12, CY - 17 + row * 12, 10, 10, 3.2), alpha=alpha,
                                 shadow=0.8))
    return icon("#7F9CFF", "#4A3EDE", "".join(tiles), "".join(g.defs))


def tilted(angle: float, content: str) -> str:
    return f'<g transform="rotate({angle} {CX} {CY})">{content}</g>'


def photos() -> str:
    """Two glass prints, the back one turned away; the front one shows a hill under the sun."""
    g = Glass()
    back = g.piece(rounded(CX - 15, CY - 13, 30, 24, 3.5), alpha=0.5, shadow=0.6, sheen=0.3)
    x, y, w, h = CX - 16, CY - 10, 32, 25
    px, py, pw, ph = x + 3, y + 3, w - 6, h - 6
    hill = (f"M{px},{py + ph - 1.5} L{px + 8},{py + 8} L{px + 12.5},{py + 12.5} L{px + 17},{py + 9.5} "
            f"L{px + pw},{py + ph - 3} V{py + ph - 1.5} Q{px + pw},{py + ph} {px + pw - 1.5},{py + ph} "
            f"H{px + 1.5} Q{px},{py + ph} {px},{py + ph - 1.5} Z")
    front = (g.piece(rounded(x, y, w, h, 3.5), alpha=0.96)
             + g.piece(rounded(px, py, pw, ph, 1.8), color="#79C2FF", alpha=0.55, shadow=0, sheen=0.25, rim=0, glow=0)
             + g.piece(hill, color="#2FBF86", alpha=0.92, shadow=0.3, sheen=0.35, rim=0.4, glow=0)
             + g.piece(circle(px + 19.5, py + 5, 2.9), color="#FFC93C", alpha=0.97, shadow=0.3, sheen=0.5, rim=0.4,
                       glow=0))
    return icon("#FFA36E", "#EE4F7D", tilted(-9, back) + tilted(4, front), "".join(g.defs))


def videos() -> str:
    """A frosted strip of film with a play button of clear glass in its frame."""
    g = Glass()
    x, y, w, h = CX - 18, CY - 12, 36, 24
    holes = " ".join(rounded(x + 3.2 + i * 5.2, y + 1.9, 3, 2.4, 0.8) + " "
                     + rounded(x + 3.2 + i * 5.2, y + h - 4.3, 3, 2.4, 0.8) for i in range(6))
    strip = rounded(x, y, w, h, 5) + " " + holes + " " + rounded(x + 2.6, y + 6, w - 5.2, h - 12, 2)
    play = polygon([(CX - 3.6, CY - 5), (CX + 5.6, CY), (CX - 3.6, CY + 5)])
    art = (g.piece(strip, alpha=0.95, evenodd=True)
           + g.piece(play, alpha=0.97, shadow=0.8, sheen=0.5))
    return icon("#8C7BFF", "#3A1FB8", art, "".join(g.defs))


def calculator() -> str:
    """A frosted calculator: a display of dark glass over a grid of glass keys, = in mint."""
    g = Glass()
    x, y, w, h = CX - 14, CY - 18, 28, 36
    keys = []
    for row in range(3):
        for col in range(3):
            last = row == 2 and col == 2
            keys.append(g.piece(rounded(x + 4.7 + col * 6.8, y + 15.2 + row * 6.8, 5, 5, 1.6),
                                color="#2FD3A0" if last else "#7D8A9E", alpha=0.95 if last else 0.5,
                                shadow=0.3, sheen=0.35, rim=0.5, glow=0))
    art = (g.piece(rounded(x, y, w, h, 6), alpha=0.95)
           + g.piece(rounded(x + 3.5, y + 3.5, w - 7, 8.5, 2.5), color="#1E2A3A", alpha=0.85, shadow=0, sheen=0.25,
                     rim=0.4, glow=0)
           + g.piece(rounded(x + w - 13, y + 6.6, 7.5, 2.3, 1.15), color="#7DF5C8", alpha=0.95, shadow=0, sheen=0,
                     rim=0, glow=0)
           + "".join(keys))
    return icon("#5BE6BE", "#0E8A74", art, "".join(g.defs))


def text_lines(g: Glass, x: float, y: float, widths, step: float = 5) -> str:
    return "".join(g.piece(rounded(x, y + i * step, wd, 2.2, 1.1), color="#5B6B82", alpha=0.5, shadow=0, sheen=0,
                           rim=0, glow=0) for i, wd in enumerate(widths))


def text_editor() -> str:
    """A frosted page of glass with lines of text and a blue text cursor."""
    g = Glass()
    x, y = CX - 13, CY - 17
    art = (g.piece(rounded(x, y, 26, 34, 4), alpha=0.96)
           + text_lines(g, x + 4.5, y + 6, [17, 14, 17, 8])
           + g.piece(rounded(x + 14, y + 20.6, 1.9, 8.6, 0.95), color="#2F7BFF", alpha=0.97, shadow=0.4, sheen=0.3,
                     rim=0, glow=0))
    return icon("#FFE58C", "#F4A422", art, "".join(g.defs))


def clock() -> str:
    """A frosted glass dial with ticks, dark hands and an orange second hand."""
    g = Glass()
    r = 19
    ticks = []
    for i in range(12):
        a = i * math.pi / 6
        inner = r - (4.2 if i % 3 == 0 else 3)
        ticks.append(f'<line x1="{CX + inner * math.sin(a):.2f}" y1="{CY - inner * math.cos(a):.2f}" '
                     f'x2="{CX + (r - 1.6) * math.sin(a):.2f}" y2="{CY - (r - 1.6) * math.cos(a):.2f}" '
                     f'stroke="#39414F" stroke-opacity="{0.85 if i % 3 == 0 else 0.5}" '
                     f'stroke-width="{1.5 if i % 3 == 0 else 1}" stroke-linecap="round"/>')

    def hand(degrees, length, width, color, back=0.0):
        a = math.radians(degrees)
        return (f'<line x1="{CX - back * math.sin(a):.2f}" y1="{CY + back * math.cos(a):.2f}" '
                f'x2="{CX + length * math.sin(a):.2f}" y2="{CY - length * math.cos(a):.2f}" '
                f'stroke="{color}" stroke-width="{width}" stroke-linecap="round"/>')
    art = (g.piece(circle(CX, CY, r), alpha=0.95)
           + "".join(ticks)
           + hand(305, 9, 2.6, "#1F2430") + hand(58, 13.5, 2, "#1F2430")
           + hand(200, 14.5, 0.9, "#FF8A3D", back=3.5)
           + f'<circle cx="{CX}" cy="{CY}" r="1.7" fill="#FF8A3D"/>')
    return icon("#424B61", "#12151D", art, "".join(g.defs))


def document_viewer() -> str:
    """A frosted document with a lens of clear glass over its lower corner."""
    g = Glass()
    x, y = CX - 15, CY - 17
    lx, ly, lr = CX + 5.5, CY + 4.5, 8.6
    art = (g.piece(rounded(x, y, 25, 32, 3.6), alpha=0.96)
           + text_lines(g, x + 4.5, y + 6, [16, 12, 16, 10])
           + g.piece(stroke_outline([(lx + lr * 0.62, ly + lr * 0.62), (lx + lr + 4.6, ly + lr + 4.6)], 3.8),
                     color="#E7ECF3", alpha=0.97, shadow=0.7, sheen=0.4)
           + g.piece(circle(lx, ly, lr - 2), color="#A6D8FF", alpha=0.32, shadow=0, sheen=0.6, rim=0, glow=0.4)
           + g.piece(circle(lx, ly, lr) + " " + circle(lx, ly, lr - 2.2), alpha=0.97, shadow=0.7, evenodd=True))
    return icon("#FF8F7C", "#DF3A50", art, "".join(g.defs))


def screenshot() -> str:
    """Four corner marks of frosted glass around a lens of blue glass."""
    g = Glass()
    x, y, w, h, arm = CX - 17, CY - 14, 34, 28, 8
    corners = [[(x, y + arm), (x, y), (x + arm, y)], [(x + w - arm, y), (x + w, y), (x + w, y + arm)],
               [(x + w, y + h - arm), (x + w, y + h), (x + w - arm, y + h)], [(x + arm, y + h), (x, y + h), (x, y + h - arm)]]
    art = ("".join(g.piece(stroke_outline(c, 3.2), alpha=0.96, shadow=0.7, sheen=0.4) for c in corners)
           + g.piece(circle(CX, CY, 8.4), alpha=0.9, shadow=0.7)
           + g.piece(circle(CX, CY, 5.8), color="#3D8BFF", alpha=0.95, shadow=0, sheen=0.55)
           + g.piece(circle(CX - 1.8, CY - 1.8, 1.5), alpha=0.9, shadow=0, sheen=0, rim=0, glow=0))
    return icon("#B3BBCB", "#555D70", art, "".join(g.defs))


def system_monitor() -> str:
    """A pane of clear glass with an activity graph in frosted glass and a lit line along its top."""
    g = Glass()
    x, y, w, h = CX - 18, CY - 15, 36, 30
    left, right, floor = x + 3, x + w - 3, y + h - 3
    points = [(left, floor - 6), (left + 5, floor - 9), (left + 9, floor - 7), (left + 14, floor - 17),
              (left + 18, floor - 11), (left + 22, floor - 14), (left + 26, floor - 20), (right, floor - 12)]
    area = ("M" + " L".join(f"{px:.2f},{py:.2f}" for px, py in points)
            + f" L{right},{floor - 1.5} Q{right},{floor} {right - 1.5},{floor} H{left + 1.5} "
            f"Q{left},{floor} {left},{floor - 1.5} Z")
    line = " ".join(f"{px:.2f},{py:.2f}" for px, py in points)
    grid = "".join(f'<line x1="{left}" y1="{gy}" x2="{right}" y2="{gy}" stroke="#fff" stroke-opacity="0.22" '
                   f'stroke-width="0.6"/>' for gy in (y + 8, y + 15))
    art = (g.piece(rounded(x, y, w, h, 6), alpha=0.14, shadow=0.4, sheen=0.2, rim=0.6, glow=0.25)
           + grid
           + g.piece(area, alpha=0.62, shadow=0, sheen=0.4, rim=0, glow=0)
           + f'<polyline points="{line}" fill="none" stroke="#fff" stroke-width="1.8" stroke-linejoin="round" '
             f'stroke-linecap="round"/>')
    return icon("#46D98C", "#0F7A4C", art, "".join(g.defs))


# The Airly mark's "a" (branding/src/logo.svg), in its own 128-unit drawing.
AIRLY_A = ("M72 58 C69.5 52 64 49 57.5 49 C47.5 49 40 56.5 40 66 C40 75.5 47.5 83 57.5 83 "
           "C64.5 83 70 78.5 72 72 M72 49 L72 75")
AIRLY_BREATH = "M72 75 C72 84 78.5 87.5 86 85.5 C94 83.5 100 77.5 108 76"


def installer() -> str:
    """Install Airly OS: the Airly mark's "a", drawn in lit glass, over a progress bar of blue glass."""
    g = Glass()
    s = 0.34
    tx, ty = CX - 74 * s, CY - 6 - 67 * s
    stroke = 'fill="none" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"'
    mark = (f'<g transform="translate({tx:.2f} {ty:.2f}) scale({s})">'
            f'<g {stroke} filter="url(#air-glow)" opacity="0.75"><path d="{AIRLY_A}" stroke="#a3bdff"/>'
            f'<path d="{AIRLY_BREATH}" stroke="url(#air-breath)"/></g>'
            f'<g {stroke}><path d="{AIRLY_A}" stroke="#a3bdff"/><path d="{AIRLY_BREATH}" stroke="url(#air-breath)"/></g></g>')
    defs = ('<linearGradient id="air-breath" gradientUnits="userSpaceOnUse" x1="76" y1="0" x2="110" y2="0">'
            '<stop offset="0" stop-color="#a3bdff"/><stop offset="1" stop-color="#a3bdff" stop-opacity="0"/>'
            '</linearGradient><filter id="air-glow" x="-50%" y="-50%" width="200%" height="200%">'
            '<feGaussianBlur stdDeviation="3.5"/></filter>')
    art = (mark
           + g.piece(rounded(CX - 13, CY + 12, 26, 3.6, 1.8), alpha=0.2, shadow=0, sheen=0.2, rim=0.5, glow=0)
           + g.piece(rounded(CX - 13, CY + 12, 16, 3.6, 1.8), color="#6F97FF", alpha=0.95, shadow=0.5, sheen=0.5))
    return icon("#3D3D48", "#111116", art, defs + "".join(g.defs))


def sparkle(x: float, y: float, r: float) -> str:
    """A four-pointed sparkle with curved sides."""
    return (f"M{x},{y - r} Q{x},{y} {x + r},{y} Q{x},{y} {x},{y + r} "
            f"Q{x},{y} {x - r},{y} Q{x},{y} {x},{y - r} Z")


def welcome() -> str:
    """The Welcome Center: the Airly mark's "a" in lit white glass on a sky-blue tile, with a glass
    sparkle beside it, a hello (KDE's Welcome Center otherwise wears Plasma's logo)."""
    g = Glass()
    s = 0.36
    tx, ty = CX - 2 - 74 * s, CY + 1 - 67 * s
    stroke = 'fill="none" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"'
    mark = (f'<g transform="translate({tx:.2f} {ty:.2f}) scale({s})">'
            f'<g {stroke} filter="url(#hi-glow)" opacity="0.6"><path d="{AIRLY_A}" stroke="#ffffff"/>'
            f'<path d="{AIRLY_BREATH}" stroke="url(#hi-breath)"/></g>'
            f'<g {stroke}><path d="{AIRLY_A}" stroke="#ffffff"/><path d="{AIRLY_BREATH}" stroke="url(#hi-breath)"/></g></g>')
    defs = ('<linearGradient id="hi-breath" gradientUnits="userSpaceOnUse" x1="76" y1="0" x2="110" y2="0">'
            '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#ffffff" stop-opacity="0"/>'
            '</linearGradient><filter id="hi-glow" x="-50%" y="-50%" width="200%" height="200%">'
            '<feGaussianBlur stdDeviation="3.5"/></filter>')
    art = (mark
           + g.piece(sparkle(CX + 12.5, CY - 11.5, 6.5), alpha=0.95, shadow=0.6, sheen=0.5, glow=0.6)
           + g.piece(sparkle(CX + 18, CY - 3.5, 3), alpha=0.8, shadow=0.4, sheen=0.4, glow=0.4))
    return icon("#8FD6FF", "#2C6EEA", art, defs + "".join(g.defs))


def camera() -> str:
    """Airly Camera: a frosted camera with a big lens of blue glass and a warm flash, on red, like a
    photo booth's curtain."""
    g = Glass()
    x, y, w, h = CX - 18, CY - 10, 36, 25
    body = rounded(x, y, w, h, 6) + " " + rounded(CX - 7, y - 4.5, 14, 7, 2.5)
    art = (g.piece(body, alpha=0.95, shadow=0.8)
           + g.piece(circle(CX, CY + 2.5, 9.6), alpha=0.9, shadow=0.7, sheen=0.4)
           + g.piece(circle(CX, CY + 2.5, 6.8), color="#2E7BFF", alpha=0.96, shadow=0, sheen=0.6)
           + g.piece(circle(CX, CY + 2.5, 3.2), color="#0B1E4A", alpha=0.9, shadow=0, sheen=0.3, rim=0, glow=0)
           + g.piece(circle(CX - 2.4, CY + 0.2, 1.4), alpha=0.95, shadow=0, sheen=0, rim=0, glow=0)
           + g.piece(circle(x + w - 5.5, y + 5, 2.1), color="#FFC93C", alpha=0.97, shadow=0.3, sheen=0.5, rim=0.4, glow=0.3))
    return icon("#FF7A6E", "#D0213F", art, "".join(g.defs))


def arc(cx: float, cy: float, r: float, start: float, end: float, steps: int = 24):
    """Points along a circle from `start` to `end` degrees (0 is to the right, clockwise)."""
    return [(cx + r * math.cos(math.radians(start + (end - start) * i / steps)),
             cy + r * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


def benchmark() -> str:
    """Airly Benchmark: a frosted gauge, green to red, with its needle well up, on indigo."""
    g = Glass()
    cy = CY + 4
    art = g.piece(circle(CX, cy, 17.5), alpha=0.95, shadow=0.8)
    for start, end, colour in ((-205, -138, "#2FCB6B"), (-128, -52, "#FFC93C"), (-42, 25, "#FF4F5E")):
        art += g.piece(stroke_outline(arc(CX, cy, 12.6, start, end), 3.6), color=colour, alpha=0.97, shadow=0.2,
                       sheen=0.4, rim=0.4, glow=0.2)
    needle = [(CX - 2.3, cy - 1.4), (CX + 7.2, cy - 8.4), (CX + 1.4, cy + 2.3)]
    art += g.piece(polygon(needle), color="#1E2A5A", alpha=0.96, shadow=0.4, sheen=0.2, rim=0, glow=0)
    art += g.piece(circle(CX, cy, 3), color="#1E2A5A", alpha=0.97, shadow=0.4, sheen=0.4, rim=0.3, glow=0)
    return icon("#8E9BFF", "#4338CA", art, "".join(g.defs))


def phone_link() -> str:
    """KDE Connect: a frosted phone with blue glass waves going out from it, on teal."""
    g = Glass()
    x, y, w, h = CX - 15, CY - 15, 17, 30
    phone = rounded(x, y, w, h, 4) + " " + rounded(x + 2, y + 3.5, w - 4, h - 8.5, 1.6)
    art = (g.piece(phone, alpha=0.96, evenodd=True)
           + g.piece(rounded(x + 2, y + 3.5, w - 4, h - 8.5, 1.6), color="#7FD8FF", alpha=0.5, shadow=0, sheen=0.35, rim=0, glow=0)
           + g.piece(rounded(x + w / 2 - 2.5, y + h - 3.6, 5, 1.6, 0.8), alpha=0.9, shadow=0, sheen=0, rim=0, glow=0))
    for r, alpha in ((7, 0.95), (12, 0.8)):
        art += g.piece(stroke_outline(arc(x + w + 1, CY, r, -48, 48), 2.6), color="#3D8BFF" if r == 7 else "#ffffff",
                       alpha=alpha, shadow=0.6, sheen=0.4)
    return icon("#4FE0C8", "#0E8C9C", art, "".join(g.defs))


def help_centre() -> str:
    """Help: a lifebuoy of frosted glass with four red glass bands, on blue."""
    g = Glass()
    outer, inner = 16, 8
    ring = circle(CX, CY, outer) + " " + circle(CX, CY, inner)
    bands = ""
    for angle in (45, 135, 225, 315):
        pts = arc(CX, CY, outer, angle - 17, angle + 17, 10) + arc(CX, CY, inner, angle + 26, angle - 26, 10)
        bands += g.piece(polygon(pts), color="#FF4F5E", alpha=0.95, shadow=0, sheen=0.45, rim=0.5, glow=0.3)
    art = g.piece(ring, alpha=0.96, evenodd=True) + bands
    return icon("#7CC3FF", "#2F5FD8", art, "".join(g.defs))


def emoji() -> str:
    """Emoji: a smiling face of warm yellow glass, on orange."""
    g = Glass()
    face = circle(CX, CY, 16)
    eyes = rounded(CX - 7, CY - 7, 3.6, 6, 1.8) + " " + rounded(CX + 3.4, CY - 7, 3.6, 6, 1.8)
    smile = stroke_outline(arc(CX, CY - 1, 9, 20, 160), 3)
    art = (g.piece(face, color="#FFD54A", alpha=0.97, shadow=0.9, sheen=0.55)
           + g.piece(eyes, color="#5A3A10", alpha=0.9, shadow=0, sheen=0.25, rim=0, glow=0)
           + g.piece(smile, color="#5A3A10", alpha=0.9, shadow=0, sheen=0.2, rim=0, glow=0))
    return icon("#FFB36B", "#F0603A", art, "".join(g.defs))


def music() -> str:
    """Apple Music (Cider): a record of dark glass with a coral label and a frosted note in front,
    on violet. An Airly drawing, not Apple's."""
    g = Glass()
    dx, dy = CX - 3, CY + 1
    grooves = " ".join(circle(dx, dy, r) for r in (12.5, 10.5, 8.5))
    record = (g.piece(circle(dx, dy, 15), color="#15121F", alpha=0.92, shadow=0.9, sheen=0.35)
              + g.piece(grooves, color="#ffffff", alpha=0.07, shadow=0, sheen=0, rim=0.35, glow=0, evenodd=True)
              + g.piece(circle(dx, dy, 5.2), color="#FF7A6B", alpha=0.97, shadow=0, sheen=0.5, rim=0.4, glow=0)
              + g.piece(circle(dx, dy, 1.3), color="#15121F", alpha=0.95, shadow=0, sheen=0, rim=0, glow=0))
    nx, ny = CX + 10, CY - 11
    note = (circle(nx - 3.2, ny + 17.5, 4.2) + " " + rounded(nx - 0.2, ny, 2.6, 18, 1.1) + " "
            + polygon([(nx + 1.2, ny), (nx + 8.5, ny + 3.2), (nx + 8.5, ny + 7.4), (nx + 1.2, ny + 4.4)]))
    art = record + g.piece(note, alpha=0.97, shadow=1, sheen=0.5)
    return icon("#B58CFF", "#5B2BD0", art, "".join(g.defs))


# Other looks ///////////////////////////////////////////////////////////////////////////////

import re  # noqa: E402

DARK_FACE = ("#3A3D46", "#121419")
ACCENT_STYLE = ('<style id="current-color-scheme" type="text/css">'
                '.ColorScheme-Highlight { color:#3d5bd9; }</style>')
ACCENT = 'fill="currentColor" class="ColorScheme-Highlight"'
FACE = re.compile(r'<linearGradient id="face"[^>]*>\s*<stop offset="0" stop-color="(#\w+)"/>\s*'
                  r'<stop offset="1" stop-color="(#\w+)"/>')
PIECE = re.compile(r'<linearGradient id="(vg-g\d+b)"[^>]*>(<stop[^>]*>)(<stop[^>]*>)</linearGradient>')


def rgb(color: str) -> tuple[float, float, float]:
    color = color.lstrip("#")
    if len(color) == 3:
        color = "".join(c * 2 for c in color)
    return tuple(int(color[i:i + 2], 16) / 255 for i in (0, 2, 4))


def luminance(color: str) -> float:
    r, g, b = rgb(color)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def mix(color: str, other: str, amount: float) -> str:
    a, b = rgb(color), rgb(other)
    return "#" + "".join(f"{round((x + (y - x) * amount) * 255):02X}" for x, y in zip(a, b))


def kind(color: str) -> str:
    """white, grey, dark or colour: what a piece of art turns into in the other looks."""
    r, g, b = rgb(color)
    high, low = max(r, g, b), min(r, g, b)
    if low > 0.85:
        return "white"
    if luminance(color) < 0.3:
        return "dark"
    if high - low < 0.35 * high:
        return "grey"
    return "colour"


def grey(color: str, lift: float) -> str:
    """The colour as a grey of the same lightness, lifted towards white."""
    value = luminance(color) ** 0.8
    value = value + (1 - value) * lift
    level = round(max(0.0, min(1.0, value)) * 255)
    return f"#{level:02x}{level:02x}{level:02x}"


def clear(svg: str, dark: bool) -> str:
    """The Clear look, like the Mac's: the tile a pane of see-through glass, the art in greys,
    lighter than its colours (dark: a smoky tile with the art lit white)."""
    face = ('<linearGradient id="face" x1="0" y1="0" x2="0" y2="1">'
            + ('<stop offset="0" stop-color="#6b6f78" stop-opacity="0.62"/><stop offset="1" stop-color="#202228" stop-opacity="0.66"/>'
               if dark else
               '<stop offset="0" stop-color="#ffffff" stop-opacity="0.62"/><stop offset="1" stop-color="#d6dae2" stop-opacity="0.42"/>'))
    svg = FACE.sub(lambda m: face, svg, count=1)
    head, rest = svg.split("</linearGradient>", 1)  # the tile's own gradient keeps its glass
    lift = 0.45 if dark else 0.2
    rest = re.sub(r'#([0-9A-Fa-f]{6}|[0-9A-Fa-f]{3})\b', lambda m: grey(m.group(0), lift), rest)
    return head + "</linearGradient>" + rest


def variant(svg: str, look: str) -> str:
    """The icon in another look: dark, tinted, tinted-dark, clear or clear-dark (see the top of
    this file)."""
    if look in ("clear", "clear-dark"):
        return clear(svg, look == "clear-dark")
    top, bottom = FACE.search(svg).groups()
    dark_tile = luminance(bottom) < 0.12 and luminance(top) < 0.35  # Terminal, Clock, Install
    glyph = mix(top, "#ffffff", 0.15)
    if look == "dark":
        if dark_tile:
            return svg
        turn = {"white": glyph}
    elif look == "tinted":
        turn = {"colour": "#ffffff" if dark_tile else "accent"}
    else:
        turn = {"colour": "accent"} if dark_tile else {"white": "accent", "colour": "#ffffff"}

    accents = []

    def piece(match):
        gid, first, second = match.groups()
        color = re.search(r'stop-color="(#\w+)"', first).group(1)
        to = turn.get(kind(color))
        if to == "accent":
            accents.append((gid, re.search(r'stop-opacity="([\d.]+)"', first).group(1)))
        elif to:
            first, second = (s.replace(f'stop-color="{color}"', f'stop-color="{to}"') for s in (first, second))
        return match.group(0)[:match.start(2) - match.start(0)] + first + second + "</linearGradient>"
    svg = PIECE.sub(piece, svg)
    for gid, alpha in accents:
        svg = svg.replace(f'fill="url(#{gid})"', f'{ACCENT} fill-opacity="{alpha}"')

    # Art drawn without glass pieces: the clock's second hand, the Airly mark, the graph's line.
    def raw(match):
        attr, color = match.groups()
        to = turn.get(kind(color))
        if color == "#a3bdff" and look != "dark":
            to = "#ffffff"  # the Airly mark (stroke and fading tail) stays one colour: white
        elif color == "#FF8A3D" and look != "dark":
            to = "accent"  # the clock's second hand, over its white dial
        if to == "accent":
            if attr == "stop-color":
                to = "#ffffff"  # gradient stops can't take the class; white reads on either tile
            else:
                return f'{attr}="currentColor" class="ColorScheme-Highlight"'
        return f'{attr}="{to}"' if to else match.group(0)
    svg = re.sub(r'(stroke|fill|stop-color)="(#FF8A3D|#a3bdff)"', raw, svg)
    svg = re.sub(r'(<(?:poly)?line\b[^>]*?)stroke="#fff"',
                 lambda m: m.group(1) + raw(re.match(r'(stroke)="(#ffffff)"', 'stroke="#ffffff"')), svg)

    if look == "tinted":
        depth = ('<linearGradient id="tint-depth" x1="0" y1="0" x2="0" y2="1">'
                 '<stop offset="0" stop-color="#fff" stop-opacity="0.30"/>'
                 '<stop offset="0.5" stop-color="#fff" stop-opacity="0"/>'
                 '<stop offset="1" stop-color="#000" stop-opacity="0.24"/></linearGradient>')
        svg = svg.replace('<path d="' + TILE + '" fill="url(#face)"/>',
                          f'<path d="{TILE}" {ACCENT}/><path d="{TILE}" fill="url(#tint-depth)"/>')
        svg = svg.replace("<defs>", "<defs>" + depth, 1)
    elif not dark_tile:
        svg = FACE.sub(lambda m: m.group(0).replace(top, DARK_FACE[0]).replace(bottom, DARK_FACE[1]), svg)
    if "ColorScheme-Highlight" in svg:
        svg = re.sub(r"(<svg\b[^>]*>)", r"\1" + ACCENT_STYLE, svg, count=1)
    return svg


TINTED_INDEX = """[Icon Theme]
Name={name}
Comment={comment}
Inherits={inherits}
Directories=apps/scalable
FollowsColorScheme=true

[apps/scalable]
Size=64
MinSize=8
MaxSize=512
Type=Scalable
Context=Applications
"""


ICONS = {
    "org.kde.dolphin": (files, ["system-file-manager", "dolphin", "file-manager"]),
    "systemsettings": (settings, ["preferences-system", "org.kde.systemsettings"]),
    "org.kde.konsole": (terminal, ["utilities-terminal", "konsole", "terminal"]),
    "plasmadiscover": (app_store, ["org.kde.discover"]),
    "user-trash": (lambda: trash(False), []),
    "user-trash-full": (lambda: trash(True), []),
    "airly-launchpad": (launchpad, []),
    "org.fedoraproject.AnacondaInstaller": (installer, ["liveinst", "anaconda"]),
    "org.kde.plasma-welcome": (welcome, ["plasma-welcome"]),
    "org.kde.gwenview": (photos, ["gwenview"]),
    "org.kde.haruna": (videos, ["haruna"]),
    "accessories-calculator": (calculator, ["org.kde.kcalc", "kcalc"]),
    "kate": (text_editor, ["org.kde.kate", "accessories-text-editor"]),
    "org.kde.kclock": (clock, ["kclock"]),
    "org.kde.okular": (document_viewer, ["okular"]),
    "spectacle": (screenshot, ["org.kde.spectacle", "applets-screenshooter"]),
    "utilities-system-monitor": (system_monitor, ["org.kde.plasma-systemmonitor", "plasma-systemmonitor"]),
    "org.airlyos.camera": (camera, ["camera-app", "accessories-camera"]),
    "org.airlyos.benchmark": (benchmark, []),
    "org.kde.kdeconnect.app": (phone_link, ["kdeconnect-app"]),
    "org.kde.khelpcenter": (help_centre, ["khelpcenter"]),
    "org.kde.plasma.emojier": (emoji, ["emojier"]),
    "sh.cider.Cider": (music, ["cider"]),
}

QT_SHEET = Path("/tmp/claude-1000/s/998299167754/scratchpad/qtrender/sheet.py")


def sheet(path: Path, names) -> None:
    """A preview of the icons, on a light and a dark background."""
    import subprocess
    files_ = [str(OUT / f"{name}.svg") for name in names]
    for bg, suffix in (("#ececec", "light"), ("#1d2b55", "dark")):
        out = path.with_name(f"{path.stem}-{suffix}{path.suffix}")
        if QT_SHEET.exists():
            subprocess.run([sys.executable, str(QT_SHEET), str(out), "128", bg, *files_], check=True)
        else:
            subprocess.run(["rsvg-convert", "-w", "128", "-o", str(out), files_[0]], check=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (make, aliases) in ICONS.items():
        (OUT / f"{name}.svg").write_text(make())
        for alias in aliases:
            link = OUT / f"{alias}.svg"
            if link.is_symlink() or link.exists():
                link.unlink()
            os.symlink(f"{name}.svg", link)
        print("wrote", name, *aliases)
    (HICOLOR / "airly-launchpad.svg").write_text(launchpad())
    for look, folder in VARIANTS.items():
        folder.mkdir(parents=True, exist_ok=True)
        for old in folder.glob("*.svg"):
            old.unlink()
        for name, (make, aliases) in ICONS.items():
            (folder / f"{name}.svg").write_text(variant(make(), look))
            for alias in aliases:
                os.symlink(f"{name}.svg", folder / f"{alias}.svg")
        print("wrote the", look, "look")
    for theme, name, inherits, comment in (
            ("Airly-Tinted", "Airly Tinted", "Airly", "Airly OS icons with the core apps in the accent colour"),
            ("Airly-Tinted-Dark", "Airly Tinted Dark", "Airly-Dark", "Airly OS icons with the core apps in the accent colour"),
            ("Airly-Clear", "Airly Clear", "Airly", "Airly OS icons with the core apps in clear glass"),
            ("Airly-Clear-Dark", "Airly Clear Dark", "Airly-Dark", "Airly OS icons with the core apps in clear glass")):
        (ROOT / "system_files/usr/share/icons" / theme / "index.theme").write_text(TINTED_INDEX.format(
            name=name, inherits=inherits, comment=comment))
    if "--sheet" in sys.argv:
        sheet(Path(sys.argv[sys.argv.index("--sheet") + 1]), list(ICONS))
