#!/usr/bin/python3
"""Hand-made Vanguard icons for the core apps, in Liquid Glass: a squircle tile with light pooling
at the top and a lit rim, and art built from layered glass pieces, each with its own sheen, rim
and soft shadow (icons.py: FINISH_DEFS, Glass). Original drawings.

Writes system_files/usr/share/icons/Vanguard-Tiles/scalable/apps/*.svg (plus a copy of Launchpad in
hicolor, for other icon themes). The image build tiles every other Papirus icon around these, and
they take the place of MacTahoe's icons of the same name in Vanguard and Vanguard Dark.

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

OUT = ROOT / "system_files/usr/share/icons/Vanguard-Tiles/scalable/apps"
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


def installer() -> str:
    """Install Vanguard OS: the Vanguard mark in frosted glass over a progress bar of blue glass."""
    g = Glass()
    w, h, t = 28, 23, 3.2
    x, y = CX - w / 2, CY - 5 - h / 2
    ring = rounded(x, y, w, h, 7) + " " + rounded(x + t, y + t, w - 2 * t, h - 2 * t, 7 - t)
    art = (g.piece(ring, alpha=0.95, evenodd=True)
           + g.piece(rounded(x + 18.6, y + 6.4, 3.8, 10.2, 1.9), alpha=0.95, shadow=0.6)
           + g.piece(rounded(CX - 13, CY + 12, 26, 3.6, 1.8), alpha=0.2, shadow=0, sheen=0.2, rim=0.5, glow=0)
           + g.piece(rounded(CX - 13, CY + 12, 16, 3.6, 1.8), color="#6F97FF", alpha=0.95, shadow=0.5, sheen=0.5))
    return icon("#3D3D48", "#111116", art, "".join(g.defs))


ICONS = {
    "org.kde.dolphin": (files, ["system-file-manager", "dolphin", "file-manager"]),
    "systemsettings": (settings, ["preferences-system", "org.kde.systemsettings"]),
    "org.kde.konsole": (terminal, ["utilities-terminal", "konsole", "terminal"]),
    "plasmadiscover": (app_store, ["org.kde.discover"]),
    "user-trash": (lambda: trash(False), []),
    "user-trash-full": (lambda: trash(True), []),
    "vanguard-launchpad": (launchpad, []),
    "org.fedoraproject.AnacondaInstaller": (installer, ["liveinst", "anaconda"]),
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
    (HICOLOR / "vanguard-launchpad.svg").write_text(launchpad())
    if "--sheet" in sys.argv:
        sheet(Path(sys.argv[sys.argv.index("--sheet") + 1]), list(ICONS))
