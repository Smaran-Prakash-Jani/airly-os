#!/usr/bin/python3
"""Builds the Vanguard and Vanguard Dark Kvantum themes from MacTahoe's (LGPL-3.0).

Kvantum draws the Mac-style buttons, fields, tabs and scroll bars of Qt apps. The see-through
windows come from the glass effect (components/glass), so Kvantum's own translucency is off and
window, dialog and toolbar backgrounds are plain fills in the colour scheme's colours: the effect
recognises those colours and lets the glass through them.

Each look picks a variant through its widget style: "kvantum" uses Vanguard and "kvantum-dark"
uses VanguardDark, so open apps restyle when the look changes between light and dark.

    kvantum.py <MacTahoe-kde>/Kvantum/MacTahoe /usr/share/color-schemes /usr/share/Kvantum
"""
import configparser
import re
import sys
from pathlib import Path

THEMES = [  # (MacTahoe theme, colour scheme, Vanguard theme, comment)
    ("MacTahoe", "VanguardLight", "Vanguard", "Vanguard OS light style, based on MacTahoe by Vince Liuice"),
    ("MacTahoeDark", "VanguardDark", "VanguardDark", "Vanguard OS dark style, based on MacTahoe by Vince Liuice"),
]


def scheme_colours(path: Path) -> dict[str, str]:
    """Kvantum colour keys from a KDE colour scheme."""
    scheme = configparser.ConfigParser(interpolation=None, strict=False)
    scheme.optionxform = str
    scheme.read(path)

    def colour(section: str, key: str) -> str:
        return "#%02x%02x%02x" % tuple(int(part) for part in scheme[f"Colors:{section}"][key].split(",")[:3])

    window, inactive = colour("Window", "BackgroundNormal"), colour("Window", "ForegroundInactive")
    view, alternate = colour("View", "BackgroundNormal"), colour("View", "BackgroundAlternate")
    text, window_text = colour("View", "ForegroundNormal"), colour("Window", "ForegroundNormal")
    selection, selected_text = colour("Selection", "BackgroundNormal"), colour("Selection", "ForegroundNormal")
    return {
        "window.color": window, "inactive.window.color": window,
        "base.color": view, "inactive.base.color": view,
        "alt.base.color": alternate, "inactive.alt.base.color": alternate,
        "button.color": colour("Button", "BackgroundNormal"),
        "text.color": text, "inactive.text.color": colour("View", "ForegroundInactive"),
        "window.text.color": window_text, "inactive.window.text.color": inactive,
        "button.text.color": colour("Button", "ForegroundNormal"),
        "tooltip.base.color": colour("Tooltip", "BackgroundNormal"),
        "tooltip.text.color": colour("Tooltip", "ForegroundNormal"),
        "highlight.color": selection, "inactive.highlight.color": selection,
        "highlight.text.color": selected_text, "inactive.highlight.text.color": selected_text,
        "link.color": colour("View", "ForegroundLink"), "link.visited.color": colour("View", "ForegroundVisited"),
    }


# Toolbar buttons as Liquid Glass capsules, like macOS Tahoe's: neighbouring buttons join into
# one pill (Kvantum's grouped tool buttons), each end a half circle (frame expansion). Per state:
# fill, rim along the top, rim down the sides, rim along the bottom, as (colour, opacity).
CAPSULES = {
    "MacTahoeDark": {
        "normal": (("#ffffff", .10), ("#ffffff", .30), ("#ffffff", .16), ("#ffffff", .07)),
        "focused": (("#ffffff", .16), ("#ffffff", .36), ("#ffffff", .20), ("#ffffff", .09)),
        "pressed": (("#ffffff", .24), ("#ffffff", .40), ("#ffffff", .24), ("#ffffff", .12)),
        "toggled": (("#ffffff", .26), ("#ffffff", .42), ("#ffffff", .26), ("#ffffff", .12)),
        "normal-inactive": (("#ffffff", .07), ("#ffffff", .20), ("#ffffff", .11), ("#ffffff", .05)),
        "toggled-inactive": (("#ffffff", .18), ("#ffffff", .30), ("#ffffff", .18), ("#ffffff", .08)),
    },
    "MacTahoe": {
        "normal": (("#ffffff", .62), ("#ffffff", .95), ("#000000", .05), ("#000000", .10)),
        "focused": (("#ffffff", .82), ("#ffffff", 1.0), ("#000000", .06), ("#000000", .12)),
        "pressed": (("#000000", .10), ("#ffffff", .60), ("#000000", .08), ("#000000", .14)),
        "toggled": (("#000000", .12), ("#ffffff", .55), ("#000000", .09), ("#000000", .15)),
        "normal-inactive": (("#ffffff", .45), ("#ffffff", .80), ("#000000", .04), ("#000000", .07)),
        "toggled-inactive": (("#000000", .08), ("#ffffff", .45), ("#000000", .06), ("#000000", .10)),
    },
}
CAPSULE = "vgtbutton"

# Selected and pointed-at items in lists, sidebars and icon views, as in the Finder: rows (up to
# SELECTION_ROW pixels tall: the sidebar, list and column views) become capsules, taller icon-view
# selections rounded rectangles; each a soft fill with a bright hairline rim all round, like the
# capsule buttons. MacTahoe's own grey selection colours, so text on them reads the same.
SELECTION_ROW = 36
SELECTIONS = {
    "MacTahoeDark": {
        "focused": (("#ffffff", .10), ("#ffffff", .16)),
        "toggled": (("#ffffff", .15), ("#ffffff", .26)),
        "pressed": (("#ffffff", .20), ("#ffffff", .30)),
        "focused-inactive": (("#ffffff", .07), ("#ffffff", .10)),
        "toggled-inactive": (("#ffffff", .12), ("#ffffff", .18)),
        "pressed-inactive": (("#ffffff", .14), ("#ffffff", .20)),
    },
    "MacTahoe": {
        "focused": (("#000000", .07), ("#ffffff", .70)),
        "toggled": (("#000000", .12), ("#ffffff", .85)),
        "pressed": (("#000000", .17), ("#ffffff", .85)),
        "focused-inactive": (("#000000", .05), ("#ffffff", .50)),
        "toggled-inactive": (("#000000", .09), ("#ffffff", .60)),
        "pressed-inactive": (("#000000", .12), ("#ffffff", .60)),
    },
}
SELECTION = "vgitemview"


def capsule_svg(states: dict, name_prefix: str = CAPSULE, x: int = 4000) -> str:
    """SVG elements for capsules: Kvantum's nine frame pieces per state. `states` maps a state to
    (fill, rim along the top, rim down the sides, rim along the bottom), or to (fill, rim) for one
    rim all round.

    In an expanded frame Kvantum scales each corner to half the button's height and draws no
    interior, so every piece carries the fill as well as its stretch of rim. Corners are drawn
    at 16 units, about the size they're shown at, so the 1-unit rim stays a hairline."""
    S, W = 16, 4  # corner size, stretchable edge length
    out = [f'<g id="vanguard-{name_prefix}">']

    def paint(colour):
        return f'fill="{colour[0]}" fill-opacity="{colour[1]}"'

    def stroke(colour):
        return f'fill="none" stroke="{colour[0]}" stroke-opacity="{colour[1]}" stroke-width="1"'

    for row, (state, colours) in enumerate(states.items()):
        fill, top, side, bottom = colours if len(colours) == 4 else (colours[0], colours[1], colours[1], colours[1])
        x0, y0 = x, 4000 + row * 40
        name = f"{name_prefix}-{state}"
        r = S - .5
        a, b, c = x0, x0 + S, x0 + S + W  # columns
        d, e, f = y0, y0 + S, y0 + S + W  # rows
        out += [
            f'<g id="{name}-topleft"><path d="M {a+S},{d+S} L {a},{d+S} A {S},{S} 0 0 1 {a+S},{d} Z" {paint(fill)}/>'
            f'<path d="M {a+.5},{d+S} A {r},{r} 0 0 1 {a+S},{d+.5}" {stroke(top)}/></g>',
            f'<g id="{name}-top"><rect x="{b}" y="{d}" width="{W}" height="{S}" {paint(fill)}/>'
            f'<rect x="{b}" y="{d}" width="{W}" height="1" {paint(top)}/></g>',
            f'<g id="{name}-topright"><path d="M {c},{d+S} L {c},{d} A {S},{S} 0 0 1 {c+S},{d+S} Z" {paint(fill)}/>'
            f'<path d="M {c},{d+.5} A {r},{r} 0 0 1 {c+S-.5},{d+S}" {stroke(top)}/></g>',
            f'<g id="{name}-left"><rect x="{a}" y="{e}" width="{S}" height="{W}" {paint(fill)}/>'
            f'<rect x="{a}" y="{e}" width="1" height="{W}" {paint(side)}/></g>',
            f'<rect id="{name}" x="{b}" y="{e}" width="{W}" height="{W}" {paint(fill)}/>',
            f'<g id="{name}-right"><rect x="{c}" y="{e}" width="{S}" height="{W}" {paint(fill)}/>'
            f'<rect x="{c+S-1}" y="{e}" width="1" height="{W}" {paint(side)}/></g>',
            f'<g id="{name}-bottomleft"><path d="M {a+S},{f} L {a+S},{f+S} A {S},{S} 0 0 1 {a},{f} Z" {paint(fill)}/>'
            f'<path d="M {a+S},{f+S-.5} A {r},{r} 0 0 1 {a+.5},{f}" {stroke(bottom)}/></g>',
            f'<g id="{name}-bottom"><rect x="{b}" y="{f}" width="{W}" height="{S}" {paint(fill)}/>'
            f'<rect x="{b}" y="{f+S-1}" width="{W}" height="1" {paint(bottom)}/></g>',
            f'<g id="{name}-bottomright"><path d="M {c},{f} L {c+S},{f} A {S},{S} 0 0 1 {c},{f+S} Z" {paint(fill)}/>'
            f'<path d="M {c+S-.5},{f} A {r},{r} 0 0 1 {c},{f+S-.5}" {stroke(bottom)}/></g>',
        ]
    out.append("</g>")
    return "\n".join(out)


def set_key(text: str, section: str, key: str, value: str) -> str:
    """Sets `key` in `[section]` of a kvconfig, keeping the rest of the file as it is."""
    match = re.search(r"^\[%s\]\n(.*?)(?=^\[|\Z)" % re.escape(section), text, re.S | re.M)
    if match is None:
        raise SystemExit(f"kvantum.py: no [{section}] section; MacTahoe's Kvantum theme changed")
    body = match.group(1)
    line = re.compile(r"^%s=.*$" % re.escape(key), re.M)
    body = line.sub(f"{key}={value}", body, count=1) if line.search(body) else f"{key}={value}\n{body}"
    return text[:match.start(1)] + body + text[match.end(1):]


def main(source: Path, schemes: Path, out: Path) -> None:
    for mactahoe, scheme, name, comment in THEMES:
        text = (source / f"{mactahoe}.kvconfig").read_text()
        text = set_key(text, "%General", "comment", comment)
        # The glass effect makes windows see-through; Kvantum's own translucency would hide it.
        text = set_key(text, "%General", "translucent_windows", "false")
        text = set_key(text, "%General", "reduce_window_opacity", "0")
        if mactahoe == "MacTahoeDark":
            # MacTahoe's dark menu artwork is nearly solid (its light one is already see-through),
            # so the glass KWin draws behind menus barely showed: let 70 % of it through.
            text = set_key(text, "%General", "reduce_menu_opacity", "70")
        for section in ("Window", "Dialog", "Toolbar"):
            text = set_key(text, section, "interior", "false")
        # Capsule toolbar buttons (CAPSULES).
        text = set_key(text, "%General", "group_toolbar_buttons", "true")
        text = set_key(text, "ToolbarButton", "frame.element", CAPSULE)
        text = set_key(text, "ToolbarButton", "interior.element", CAPSULE)
        text = set_key(text, "ToolbarButton", "frame.expansion", "64")
        if mactahoe == "MacTahoe":
            text = set_key(text, "ToolbarButton", "text.toggle.color", "#242424")  # "#" missing upstream
        # Capsule selections (SELECTIONS). The frame keeps its size: Kvantum adds it to the text's
        # padding in lists and combo boxes.
        text = set_key(text, "ItemView", "frame.element", SELECTION)
        text = set_key(text, "ItemView", "interior.element", SELECTION)
        text = set_key(text, "ItemView", "frame.expansion", str(SELECTION_ROW))
        for key, value in scheme_colours(schemes / f"{scheme}.colors").items():
            text = set_key(text, "GeneralColors", key, value)
        folder = out / name
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{name}.kvconfig").write_text(text)
        svg = (source / f"{mactahoe}.svg").read_text()
        end = svg.rindex("</svg>")
        extra = capsule_svg(CAPSULES[mactahoe]) + "\n" + capsule_svg(SELECTIONS[mactahoe], SELECTION, 4200)
        (folder / f"{name}.svg").write_text(svg[:end] + extra + "\n" + svg[end:])
        print(f"Kvantum: {folder}")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
