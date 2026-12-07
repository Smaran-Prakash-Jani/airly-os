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
import shutil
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
        for key, value in scheme_colours(schemes / f"{scheme}.colors").items():
            text = set_key(text, "GeneralColors", key, value)
        folder = out / name
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{name}.kvconfig").write_text(text)
        shutil.copyfile(source / f"{mactahoe}.svg", folder / f"{name}.svg")
        print(f"Kvantum: {folder}")


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]))
