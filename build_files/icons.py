#!/usr/bin/python3
"""Builds the Vanguard Tiles icon themes from Papirus at image build time.

Vanguard and Vanguard Dark (mac-icons.py) start from MacTahoe and fall back to these themes for
every app MacTahoe has no icon for, and for the MacTahoe icons that copy Apple's. Every Papirus app icon is placed on the Vanguard squircle tile, so the dock, Launchpad and app
lists show one consistent shape, like a Mac. Icons that already are a full square tile are clipped
to the squircle instead of being boxed twice. Small sizes (menus, tabs, the tray) stay plain
Papirus, where a tile would make the symbol too small to read. Hand-made icons already present in
the output folder are kept.

Every other kind of icon (actions, status, panel, places, symbolic...) is linked in from Papirus-Light
(or Papirus-Dark for Vanguard Tiles Dark), folder by folder. KDE looks for a name, and then for shorter
forms of it ("display-brightness-symbolic", "display-brightness", ...), inside one theme before it
tries the themes that theme inherits from; without those folders, a shorter name that matches an
app tile would win over the exact symbol from Papirus.

    icons.py /usr/share/icons/Papirus /usr/share/icons/Vanguard-Tiles
"""
import configparser
import gzip
import math
import os
import re
import sys
from pathlib import Path

APPLICATIONS = Path("/usr/share/applications")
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

# The Liquid Glass finish every Vanguard tile shares (hand-made icons, Papirus tiles, Settings
# panes): a soft shadow under the tile, light pooling at the top and a little shade at the
# bottom, then over the art a soft glow along the inside of the edge and a rim lit from the
# upper left and lower right, like the edge of a glass tile. Qt's SVG renderer (KDE's) draws the
# blur filters and gradient strokes used here the same as librsvg (GTK's) does.
FINISH_DEFS = (
    '<filter id="vg-soft" x="-25%" y="-25%" width="150%" height="150%"><feGaussianBlur stdDeviation="1.5"/></filter>'
    '<filter id="vg-softer" x="-25%" y="-25%" width="150%" height="150%"><feGaussianBlur stdDeviation="0.6"/></filter>'
    '<filter id="vg-glow" x="-25%" y="-25%" width="150%" height="150%"><feGaussianBlur stdDeviation="1"/></filter>'
    '<filter id="vg-piece-shadow" x="-40%" y="-40%" width="180%" height="180%"><feGaussianBlur stdDeviation="1.1"/></filter>'
    '<filter id="vg-piece-glow" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="0.7"/></filter>'
    f'<clipPath id="vg-clip"><path d="{TILE}"/></clipPath>'
    '<radialGradient id="vg-pool" cx="0.3" cy="0" r="0.95">'
    '<stop offset="0" stop-color="#fff" stop-opacity="0.34"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>'
    '<linearGradient id="vg-shade" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0.5" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.13"/></linearGradient>'
    '<linearGradient id="vg-rim" x1="0.2" y1="0" x2="0.8" y2="1">'
    '<stop offset="0" stop-color="#fff" stop-opacity="0.95"/><stop offset="0.42" stop-color="#fff" stop-opacity="0.14"/>'
    '<stop offset="0.62" stop-color="#fff" stop-opacity="0.08"/><stop offset="1" stop-color="#fff" stop-opacity="0.6"/></linearGradient>'
)


def finish_under() -> str:
    """The tile's shadow: wide and soft, with a tighter one where it meets the ground."""
    return (f'<path d="{TILE}" fill="#000" fill-opacity="0.30" filter="url(#vg-soft)" transform="translate(0,1.7)"/>'
            f'<path d="{TILE}" fill="#000" fill-opacity="0.16" filter="url(#vg-softer)" transform="translate(0,0.5)"/>')


def finish_light() -> str:
    """Over the tile's background, under its art: light pooling at the top, shade at the bottom."""
    return f'<path d="{TILE}" fill="url(#vg-pool)"/><path d="{TILE}" fill="url(#vg-shade)"/>'


def finish_over() -> str:
    """Over the art: the glow inside the edge, the lit rim, and a hairline for light backgrounds."""
    return (f'<g clip-path="url(#vg-clip)">'
            f'<path d="{TILE}" fill="none" stroke="#fff" stroke-opacity="0.24" stroke-width="3.4" filter="url(#vg-glow)"/>'
            f'<path d="{TILE}" fill="none" stroke="url(#vg-rim)" stroke-width="1.6"/>'
            '</g>'
            f'<path d="{TILE}" fill="none" stroke="#000" stroke-opacity="0.16" stroke-width="0.5"/>')


class Glass:
    """Glass pieces for the art on a tile: each a translucent body with a sheen at the top, a rim
    lit like the tile's and a soft shadow under it. Collects the gradients the pieces need."""

    def __init__(self, prefix: str = "vg-g"):
        self.prefix = prefix
        self.count = 0
        self.defs: list[str] = []

    def piece(self, d: str, color: str = "#ffffff", alpha: float = 0.94, shadow: float = 1.0,
              sheen: float = 0.42, rim: float = 0.9, evenodd: bool = False, glow: float = 0.55) -> str:
        self.count += 1
        gid = f"{self.prefix}{self.count}"
        self.defs.append(
            f'<linearGradient id="{gid}b" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="{color}" stop-opacity="{alpha:.3f}"/>'
            f'<stop offset="1" stop-color="{color}" stop-opacity="{alpha * 0.74:.3f}"/></linearGradient>'
            f'<linearGradient id="{gid}s" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="#fff" stop-opacity="{sheen:.3f}"/>'
            f'<stop offset="0.55" stop-color="#fff" stop-opacity="0"/></linearGradient>'
            f'<linearGradient id="{gid}r" x1="0.15" y1="0" x2="0.85" y2="1">'
            f'<stop offset="0" stop-color="#fff" stop-opacity="{rim:.3f}"/>'
            f'<stop offset="0.5" stop-color="#fff" stop-opacity="{rim * 0.13:.3f}"/>'
            f'<stop offset="1" stop-color="#fff" stop-opacity="{rim * 0.5:.3f}"/></linearGradient>')
        rule = ' fill-rule="evenodd"' if evenodd else ""
        if glow:
            # The glow inside the piece's edges: light caught in the thickness of the glass.
            self.defs.append(f'<clipPath id="{gid}c"><path d="{d}"{rule.replace("fill-", "clip-")}/></clipPath>')
        out = []
        if shadow:
            out.append(f'<path d="{d}"{rule} fill="#000" fill-opacity="{0.24 * shadow:.3f}" '
                       'filter="url(#vg-piece-shadow)" transform="translate(0,1.3)"/>')
        out.append(f'<path d="{d}"{rule} fill="url(#{gid}b)"/>')
        if glow:
            out.append(f'<g clip-path="url(#{gid}c)"><path d="{d}" fill="none" stroke="#fff" '
                       f'stroke-opacity="{glow:.3f}" stroke-width="2.4" filter="url(#vg-piece-glow)"/></g>')
        if sheen:
            out.append(f'<path d="{d}"{rule} fill="url(#{gid}s)"/>')
        if rim:
            out.append(f'<path d="{d}"{rule} fill="none" stroke="url(#{gid}r)" stroke-width="0.7"/>')
        return "".join(out)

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
    shadows = f"<defs>{FINISH_DEFS}</defs>{finish_under()}"
    rect = tile_rect(svg)
    if rect:
        # Already a square tile: scale its background to cover the squircle, art centred.
        x, y, w, h = rect
        scale = max(BODY / w, BODY / h)
        size = CANVAS * scale
        inner = nested(svg, CANVAS / 2 - (x + w / 2) * scale, BODY_Y + BODY / 2 - (y + h / 2) * scale, size)
        if inner is None:
            return None
        body = (f'<g clip-path="url(#vg-clip)">{inner}</g>'
                f'{finish_light()}{finish_over()}')
    else:
        inner = nested(svg, (CANVAS - GLYPH) / 2, BODY_Y + (BODY - GLYPH) / 2, GLYPH)
        if inner is None:
            return None
        body = ('<linearGradient id="vg-face" x1="0" y1="0" x2="0" y2="1">'
                '<stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#e6e9ef"/></linearGradient>'
                f'<path d="{TILE}" fill="url(#vg-face)"/>{finish_light()}'
                f"{inner}{finish_over()}")
    namespaces = {'xmlns:xlink="http://www.w3.org/1999/xlink"'} | NAMESPACES
    NAMESPACES.clear()
    return (f'<svg xmlns="http://www.w3.org/2000/svg" {" ".join(sorted(namespaces))} '
            f'width="{CANVAS}" height="{CANVAS}" viewBox="0 0 {CANVAS} {CANVAS}">{shadows}{body}</svg>\n')


def other_folders(variant: Path) -> list[tuple[str, dict]]:
    """Every folder of a Papirus variant except its app folders, with its index.theme section."""
    index = configparser.ConfigParser(interpolation=None, strict=False)
    index.optionxform = str
    index.read(variant / "index.theme")
    head = index["Icon Theme"]
    folders, seen = [], set()
    for key in ("Directories", "ScaledDirectories"):
        for folder in filter(None, head.get(key, "").split(",")):
            parts = folder.split("/")
            if folder in seen or ("symbolic" not in parts and parts[-1] in ("apps", "categories")):
                continue
            seen.add(folder)
            if index.has_section(folder) and (variant / folder).exists():
                folders.append((folder, dict(index[folder])))
    return folders


def index_theme(name: str, inherits: str, folders: list[tuple[str, dict]]) -> str:
    own = ["scalable/apps"] + [f"{s}/apps" for s in SMALL_SIZES]
    lines = ["[Icon Theme]", f"Name={name}",
             "Comment=Vanguard OS: app icons on rounded tiles, everything else from Papirus",
             f"Inherits={inherits},breeze,hicolor", "Example=folder",
             "Hidden=true",  # a fallback for Vanguard and Vanguard Dark, not a choice of its own
             "",
             "DisplayDepth=32", "FollowsColorScheme=true",
             f"Directories={','.join(own + [f for f, _ in folders])}", "",
             "[scalable/apps]", "Size=64", "MinSize=32", "MaxSize=1024", "Context=Applications", "Type=Scalable", ""]
    for s in SMALL_SIZES:
        size = int(s.split("x")[0])
        lines += [f"[{s}/apps]", f"Size={size}"] + (["Scale=2"] if s.endswith("@2x") else []) + \
                 ["Context=Applications", "Type=Fixed", ""]
    for folder, section in folders:
        lines += [f"[{folder}]"] + [f"{k}={v}" for k, v in section.items()] + [""]
    return "\n".join(lines)


def link(target: Path, source: Path) -> None:
    """Makes `target` a relative link to the folder `source`, unless it already exists."""
    target.parent.mkdir(parents=True, exist_ok=True)
    if not target.exists() and not target.is_symlink():
        os.symlink(os.path.relpath(source, target.parent), target)


def finish_theme(out: Path, name: str, papirus: Path, variant: str, tiles: Path) -> None:
    """Links the tiles, the small Papirus app icons and the variant's other folders into `out`."""
    link(out / "scalable" / "apps", tiles)
    for s in SMALL_SIZES:
        link(out / s / "apps", papirus / s / "apps")
    folders = other_folders(papirus.parent / variant)
    for folder, _ in folders:
        link(out / folder, papirus.parent / variant / folder)
    (out / "index.theme").write_text(index_theme(name, variant, folders))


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


def visible_app_icons() -> set[str]:
    """The icon names of the apps shown in Launchpad and app lists."""
    names = set()
    for desktop in APPLICATIONS.glob("*.desktop"):
        entry = configparser.ConfigParser(interpolation=None, strict=False)
        entry.optionxform = str
        try:
            entry.read(desktop, encoding="utf-8")
        except (configparser.Error, UnicodeDecodeError):
            continue
        if not entry.has_section("Desktop Entry"):
            continue
        fields = entry["Desktop Entry"]
        if fields.get("Type") != "Application" or "true" in (fields.get("NoDisplay", "").lower(), fields.get("Hidden", "").lower()):
            continue
        icon = fields.get("Icon", "").strip()
        if icon and "/" not in icon:
            names.add(icon)
    return names


def fallback_source(name: str, icons: Path) -> Path | None:
    """The best drawing for an app icon Papirus has no app icon for: the app's own, a Breeze app
    icon, or else the largest Papirus or Breeze symbol of that name."""
    candidates = [icons / "hicolor" / "scalable" / "apps" / f"{name}.svg"]
    candidates += [icons / "breeze" / "apps" / size / f"{name}.svg" for size in ("48", "32")]
    for size in ("48x48", "32x32", "24x24", "22x22"):
        candidates += sorted((icons / "Papirus" / size).glob(f"*/{name}.svg"))
    for size in ("48", "32", "24", "22"):
        candidates += sorted((icons / "breeze").glob(f"*/{size}/{name}.svg"))
    return next((c for c in candidates if c.is_file()), None)


def tiled(apps: Path, name: str) -> bool:
    return any((apps / f"{name}{ext}").exists() for ext in (".svg", ".svgz"))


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
    # Apps with an icon Papirus draws only as a toolbar symbol, or not at all (KDE's crash and
    # debugging tools), get a tile too, so no app in Launchpad stands bare. Toolbars still get the
    # symbol: within a theme, KDE takes the folder of the closest size, and the 16-24 px symbol
    # folders are linked into Vanguard below.
    fallbacks = 0
    for name in sorted(visible_app_icons()):
        if tiled(apps, name) or (source := fallback_source(name, papirus.parent)) is None:
            continue
        wrapped = wrap(source.read_text(errors="replace"))
        if wrapped is not None:
            with gzip.open(apps / f"{name}.svgz", "wt", compresslevel=9) as f:
                f.write(wrapped)
            fallbacks += 1
    finish_theme(out, "Vanguard Tiles", papirus, "Papirus-Light", apps)
    # Dark: the same tiles, with Papirus-Dark for everything else.
    finish_theme(out.parent / f"{out.name}-Dark", "Vanguard Tiles Dark", papirus, "Papirus-Dark", apps)
    print(f"Vanguard tiles: {made} tiled, {fallbacks} from other sources, {links} links, "
          f"{kept} hand-made kept, {skipped} skipped")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
