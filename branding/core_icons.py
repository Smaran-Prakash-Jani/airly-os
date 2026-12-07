#!/usr/bin/python3
"""Hand-made Vanguard icons for the core apps, on the same squircle tile as every other icon.

Writes system_files/usr/share/icons/Vanguard-Tiles/scalable/apps/*.svg (plus a copy of Launchpad in
hicolor, for other icon themes). The image build tiles every other Papirus icon around these, and
they take the place of MacTahoe's icons of the same name in Vanguard and Vanguard Dark.
"""
import math
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "build_files"))
from icons import BODY, BODY_X, BODY_Y, CANVAS, SHADOW_FAR, SHADOW_NEAR, TILE  # noqa: E402

OUT = ROOT / "system_files/usr/share/icons/Vanguard-Tiles/scalable/apps"
HICOLOR = ROOT / "system_files/usr/share/icons/hicolor/scalable/apps"
CX = CANVAS / 2
CY = BODY_Y + BODY / 2


def icon(top: str, bottom: str, art: str, defs: str = "") -> str:
    """A tile with a vertical gradient, a soft top sheen, a hairline edge and the art on top."""
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">
  <defs>
    <linearGradient id="face" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{top}"/>
      <stop offset="1" stop-color="{bottom}"/>
    </linearGradient>
    <linearGradient id="sheen" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity="0.22"/>
      <stop offset="0.45" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    {defs}
  </defs>
  <path d="{SHADOW_FAR}" fill="#000" fill-opacity="0.06"/>
  <path d="{SHADOW_NEAR}" fill="#000" fill-opacity="0.13"/>
  <path d="{TILE}" fill="url(#face)"/>
  <path d="{TILE}" fill="url(#sheen)"/>
  {art}
  <path d="{TILE}" fill="none" stroke="#000" stroke-opacity="0.12" stroke-width="0.6"/>
</svg>
'''


def files() -> str:
    # A folder: back panel with a tab, and a lighter front panel.
    x, y, w, h = CX - 16, CY - 11, 32, 23
    back = (f"M{x},{y + 3} q0,-3 3,-3 h8.5 q1.6,0 2.6,1.3 l1.4,1.7 h13.5 q3,0 3,3 "
            f"v{h - 5} q0,3 -3,3 h-26 q-3,0 -3,-3 Z")
    front = f'<rect x="{x}" y="{y + 7}" width="{w}" height="{h - 7}" rx="3" fill="#fff"/>'
    return icon("#62B4FF", "#2266E8", f'''<path d="{back}" fill="#fff" fill-opacity="0.55"/>
  {front}
  <rect x="{x + 6}" y="{y + 12.5}" width="{w - 12}" height="1.6" rx="0.8" fill="#2D72EC" fill-opacity="0.35"/>''')


def settings() -> str:
    # A gear: twelve teeth around a ring, drawn as one even-odd path.
    teeth, outer, inner, hole = 12, 17.5, 13.6, 6.2
    points = []
    for i in range(teeth * 2):
        r = outer if i % 2 == 0 else inner
        for half in (-1, 1):
            a = (i + half * 0.32) * math.pi / teeth - math.pi / 2
            points.append(f"{CX + r * math.cos(a):.2f},{CY + r * math.sin(a):.2f}")
    gear = "M" + " L".join(points) + " Z"
    ring = f"M{CX + hole},{CY} a{hole},{hole} 0 1,0 {-2 * hole},0 a{hole},{hole} 0 1,0 {2 * hole},0 Z"
    return icon("#A9AEB7", "#5F646D", f'''<path d="{gear} {ring}" fill-rule="evenodd" fill="url(#steel)"/>
  <circle cx="{CX}" cy="{CY}" r="{hole + 3.4}" fill="none" stroke="#000" stroke-opacity="0.12" stroke-width="1.2"/>''',
                defs='<linearGradient id="steel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FBFBFC"/>'
                     '<stop offset="1" stop-color="#D6D9DE"/></linearGradient>')


def terminal() -> str:
    x, y = BODY_X + 10, BODY_Y + 13
    return icon("#3A3C42", "#17181B", f'''<path d="M{x},{y} l7.5,6 l-7.5,6" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>
  <rect x="{x + 11}" y="{y + 10.5}" width="10" height="3" rx="1.5" fill="#fff" fill-opacity="0.85"/>''')


def app_store() -> str:
    # A tapered shopping bag with a down arrow: get apps.
    top, bottom, h = 22, 28, 20
    y = CY - 7
    body = (f"M{CX - top / 2},{y} h{top} l{(bottom - top) / 2},{h - 3} q0.3,3 -3,3 h-{bottom - 6} "
            f"q-3.3,0 -3,-3 Z")
    return icon("#4FC3FF", "#1C5FE6", f'''<path d="M{CX - 6.5},{y + 1} a6.5,6.5 0 0 1 13,0" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/>
  <path d="{body}" fill="#fff" stroke="#fff" stroke-width="1" stroke-linejoin="round"/>
  <path d="M{CX},{y + 5} v9 M{CX - 4},{y + 10} l4,4 l4,-4" fill="none" stroke="#2A6CEB" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>''')


def trash(full: bool) -> str:
    # A bin with ribs; paper peeks out when it holds something.
    x, y, w, h = CX - 11, CY - 8, 22, 23
    paper = (f'<path d="M{CX - 7},{y + 1} l3,-9 l8,2 l-2,7 Z" fill="#fff" stroke="#8A9099" stroke-width="0.8"/>'
             if full else "")
    ribs = "".join(f'<path d="M{CX + dx},{y + 6} v{h - 10}" stroke="#7D838C" stroke-width="1.6" stroke-linecap="round"/>'
                   for dx in (-5.5, 0, 5.5))
    return icon("#F4F5F7", "#D9DCE1", f'''{paper}
  <path d="M{x},{y} h{w} l-1.8,{h} q-0.2,1.6 -1.8,1.6 h-12.8 q-1.6,0 -1.8,-1.6 Z" fill="#fff" stroke="#8A9099" stroke-width="1.2" stroke-linejoin="round"/>
  <rect x="{x - 2}" y="{y - 3}" width="{w + 4}" height="3.6" rx="1.8" fill="#9AA0A8"/>
  {ribs}''')


def launchpad() -> str:
    tiles = []
    for row in range(3):
        for col in range(3):
            opacity = 0.95 - 0.12 * ((row + col) % 3)
            tiles.append(f'<rect x="{CX - 16.5 + col * 11.5}" y="{CY - 16.5 + row * 11.5}" width="10" height="10" '
                         f'rx="3" fill="#fff" fill-opacity="{opacity:.2f}"/>')
    return icon("#5B8CFF", "#3554E0", "\n  ".join(tiles))


def installer() -> str:
    """Install Vanguard OS: the Vanguard mark over a progress bar, on the mark's own dark glass."""
    w, h = 26, 22
    x, y = CX - w / 2, CY - 4 - h / 2
    art = (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6.5" fill="none" stroke="#fff" stroke-width="3"/>\n'
           f'  <rect x="{x + 17.6}" y="{y + 6}" width="3.6" height="10" rx="1.8" fill="#fff"/>\n'
           f'  <rect x="{CX - 12}" y="{CY + 12}" width="24" height="3.4" rx="1.7" fill="#fff" fill-opacity="0.22"/>\n'
           f'  <rect x="{CX - 12}" y="{CY + 12}" width="15" height="3.4" rx="1.7" fill="#6f97ff"/>')
    return icon("#3a3a42", "#121216", art)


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
