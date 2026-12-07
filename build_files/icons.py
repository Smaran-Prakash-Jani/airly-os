#!/usr/bin/python3
"""Builds the Vanguard icon theme from Papirus at image build time.

Every Papirus app icon is placed on the Vanguard squircle tile, so the dock, Launchpad and app
lists show one consistent shape, like a Mac. Icons that already are a full square tile are clipped
to the squircle instead of being boxed twice. Small sizes (menus, tabs, the tray) stay plain
Papirus, where a tile would make the symbol too small to read. Hand-made icons already present in
the output folder are kept.

    icons.py /usr/share/icons/Papirus /usr/share/icons/Vanguard
"""
import gzip
import math
import os
import re
import sys
from pathlib import Path

CANVAS = 64
BODY = 52                  # the tile, like the 824/1024 body of a Mac icon
BODY_X = (CANVAS - BODY) / 2
BODY_Y = 5
GLYPH = 38                 # a boxed icon inside the tile
SMALL_SIZES = ["16x16", "16x16@2x", "18x18", "18x18@2x", "22x22", "22x22@2x", "24x24", "24x24@2x"]


def squircle_path(x: float, y: float, size: float, exponent: float = 5.0, points: int = 96) -> str:
    """SVG path for a superellipse |u|^n + |v|^n = 1 filling the square (x, y, size, size)."""
    half = size / 2
    cx, cy = x + half, y + half
    parts = []
    for i in range(points):
        t = 2 * math.pi * i / points
        c, s = math.cos(t), math.sin(t)
        u = math.copysign(abs(c) ** (2 / exponent), c)
        v = math.copysign(abs(s) ** (2 / exponent), s)
        parts.append(f"{cx + half * u:.2f},{cy + half * v:.2f}")
    return "M" + " L".join(parts) + " Z"


TILE = squircle_path(BODY_X, BODY_Y, BODY)
SHADOW_NEAR = squircle_path(BODY_X, BODY_Y + 1.0, BODY)
SHADOW_FAR = squircle_path(BODY_X - 0.5, BODY_Y + 2.2, BODY + 1)

ROOT = re.compile(r"<svg\b[^>]*>", re.S)
ATTR = re.compile(r'([\w:-]+)\s*=\s*"([^"]*)"')
LENGTH = re.compile(r"[\d.]+")
# A first shape covering nearly the whole canvas means the icon is already a tile.
BIG_RECT = re.compile(r"<rect\b[^>]*>", re.S)


NAMESPACES = set()  # xmlns declarations the embedded icons need on the outer <svg>


def nested(svg: str, x: float, y: float, size: float) -> str | None:
    """The icon's content as a group drawn at (x, y, size, size).

    A group rather than a nested <svg>: Qt's SVG renderer, which KDE uses, skips nested <svg>
    elements, so the icon would vanish from the tile.
    """
    svg = re.sub(r"<\?xml[^>]*\?>|<!DOCTYPE[^>]*>|<!--.*?-->", "", svg, flags=re.S).strip()
    match = ROOT.search(svg)
    if not match:
        return None
    attrs = dict(ATTR.findall(match.group(0)))
    if "viewBox" in attrs:
        try:
            vx, vy, vw, vh = (float(v) for v in re.split(r"[\s,]+", attrs["viewBox"].strip()))
        except ValueError:
            return None
    else:
        try:
            vw = float(LENGTH.match(attrs.get("width", "64")).group(0))
            vh = float(LENGTH.match(attrs.get("height", "64")).group(0))
        except AttributeError:
            return None
        vx = vy = 0.0
    for key, value in attrs.items():
        if key.startswith("xmlns:"):
            NAMESPACES.add(f'{key}="{value}"')
    scale = size / max(vw, vh)
    # Centre a non-square view box in the square.
    ox = x + (size - vw * scale) / 2 - vx * scale
    oy = y + (size - vh * scale) / 2 - vy * scale
    end = svg.rfind("</svg>")
    if end < match.end():
        return None
    body = svg[match.end():end]
    return f'<g transform="translate({ox:.3f},{oy:.3f}) scale({scale:.5f})">{body}</g>'


def tile_rect(svg: str) -> tuple[float, float, float, float] | None:
    """The full-size square background of an icon that already is a tile, if it has one."""
    for rect in BIG_RECT.findall(svg)[:3]:
        attrs = dict(ATTR.findall(rect))
        if "transform" in attrs or "opacity" in attrs.get("style", ""):
            continue
        try:
            w, h = float(attrs.get("width", 0)), float(attrs.get("height", 0))
            if w >= 52 and h >= 48:
                return float(attrs.get("x", 0)), float(attrs.get("y", 0)), w, h
        except ValueError:
            continue
    return None


def wrap(svg: str) -> str | None:
    shadows = (f'<path d="{SHADOW_FAR}" fill="#000" fill-opacity="0.06"/>'
               f'<path d="{SHADOW_NEAR}" fill="#000" fill-opacity="0.13"/>')
    rect = tile_rect(svg)
    if rect:
        # Already a square tile: scale its background to cover the squircle, art centred.
        x, y, w, h = rect
        scale = max(BODY / w, BODY / h)
        size = CANVAS * scale
        inner = nested(svg, CANVAS / 2 - (x + w / 2) * scale, BODY_Y + BODY / 2 - (y + h / 2) * scale, size)
        if inner is None:
            return None
        body = (f'<clipPath id="vg-tile"><path d="{TILE}"/></clipPath>'
                f'<g clip-path="url(#vg-tile)">{inner}</g>'
                f'<path d="{TILE}" fill="none" stroke="#000" stroke-opacity="0.10" stroke-width="0.6"/>')
    else:
        inner = nested(svg, (CANVAS - GLYPH) / 2, BODY_Y + (BODY - GLYPH) / 2, GLYPH)
        if inner is None:
            return None
        body = ('<linearGradient id="vg-face" x1="0" y1="0" x2="0" y2="1">'
                '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#eceef3"/></linearGradient>'
                f'<path d="{TILE}" fill="url(#vg-face)"/>'
                f'<path d="{TILE}" fill="none" stroke="#000" stroke-opacity="0.09" stroke-width="0.6"/>'
                f"{inner}")
    namespaces = {'xmlns:xlink="http://www.w3.org/1999/xlink"'} | NAMESPACES
    NAMESPACES.clear()
    return (f'<svg xmlns="http://www.w3.org/2000/svg" {" ".join(sorted(namespaces))} '
            f'width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">{shadows}{body}</svg>\n')


def index_theme(name: str, inherits: str) -> str:
    dirs = ["scalable/apps"] + [f"{s}/apps" for s in SMALL_SIZES]
    lines = ["[Icon Theme]", f"Name={name}",
             "Comment=Vanguard OS: app icons on rounded tiles, everything else from Papirus",
             f"Inherits={inherits},breeze,hicolor", "Example=folder", "",
             "DisplayDepth=32", "FollowsColorScheme=true", f"Directories={','.join(dirs)}", "",
             "[scalable/apps]", "Size=64", "MinSize=32", "MaxSize=1024", "Context=Applications", "Type=Scalable", ""]
    for s in SMALL_SIZES:
        size = int(s.split("x")[0])
        lines += [f"[{s}/apps]", f"Size={size}"] + (["Scale=2"] if s.endswith("@2x") else []) + \
                 ["Context=Applications", "Type=Fixed", ""]
    return "\n".join(lines)


def small_symbols(papirus: Path) -> set[str]:
    """Names Papirus draws as small symbols outside its app folders (tray, menus, devices).

    A tile of the same name would win over these, since a theme is searched before the themes
    it inherits from; so those names are left to Papirus at every size.
    """
    names = set()
    for size in ("16x16", "18x18", "22x22", "24x24"):
        for context in ("actions", "devices", "emblems", "mimetypes", "panel", "places", "status"):
            folder = papirus / size / context
            if folder.is_dir() and not folder.is_symlink():
                names.update(entry.stem for entry in folder.iterdir())
    return names


def main(papirus: Path, out: Path) -> None:
    source = papirus / "64x64" / "apps"
    apps = out / "scalable" / "apps"
    apps.mkdir(parents=True, exist_ok=True)
    symbols = small_symbols(papirus)
    made = kept = links = skipped = 0
    for entry in sorted(source.iterdir()):
        if entry.suffix != ".svg":
            continue
        name = entry.stem
        if name in symbols:
            skipped += 1
            continue
        if any((apps / f"{name}{ext}").exists() or (apps / f"{name}{ext}").is_symlink() for ext in (".svg", ".svgz")):
            kept += 1
            continue
        if entry.is_symlink():
            target = Path(os.readlink(entry))
            if target.parent == Path(".") and target.suffix == ".svg":
                os.symlink(f"{target.stem}.svgz", apps / f"{name}.svgz")
                links += 1
                continue
        wrapped = wrap(entry.resolve().read_text(errors="replace"))
        if wrapped is None:
            skipped += 1
            continue
        with gzip.open(apps / f"{name}.svgz", "wt", compresslevel=9) as f:
            f.write(wrapped)
        made += 1
    # Remove links whose target was skipped.
    for link in apps.iterdir():
        if link.is_symlink() and not link.exists():
            link.unlink()
    for s in SMALL_SIZES:
        small = out / s / "apps"
        small.parent.mkdir(parents=True, exist_ok=True)
        if not small.exists():
            os.symlink(os.path.relpath(papirus / s / "apps", small.parent), small)
    (out / "index.theme").write_text(index_theme("Vanguard", "Papirus-Light"))

    # Dark: the same tiles, with Papirus-Dark for everything else.
    dark = out.parent / f"{out.name}-Dark"
    dark.mkdir(exist_ok=True)
    for d in ["scalable"] + SMALL_SIZES:
        link = dark / d
        if not link.exists():
            os.symlink(os.path.relpath(out / d, dark), link)
    (dark / "index.theme").write_text(index_theme("Vanguard Dark", "Papirus-Dark"))
    print(f"Vanguard icons: {made} tiled, {links} links, {kept} hand-made kept, {skipped} skipped")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
