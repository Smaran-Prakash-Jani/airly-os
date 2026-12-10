#!/usr/bin/python3
"""Menus and popups from the menu bar float just below it, rounded all round, like a Mac's.

Plasma opens an applet's popup flush against its panel, with the border on the panel's side
taken off: square corners at the top and a line where it meets the bar. Seen through glass,
that looks unfinished, and the glass effect can only give a whole rounded pane its lit rim and
curved edge. This edits the desktop shell package's CompactApplet.qml (the popup of every panel
applet) so panel popups keep a small gap from the bar and all four borders. Desktop widgets'
popups stay as they are.

If Plasma's file has changed so that the lines aren't found, nothing is written and the build
warns: popups then open the old way.

    floating-popups.py <CompactApplet.qml>
"""
import sys
from pathlib import Path

EDITS = [
    (
        "margin: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentPrefersFloatingApplets) ? Kirigami.Units.largeSpacing : 0",
        "margin: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentPrefersFloatingApplets) ? Kirigami.Units.largeSpacing\n"
        "            // Vanguard OS: panel popups float a little below the bar (floating-popups.py).\n"
        "            : Plasmoid.location === PlasmaCore.Types.Floating ? 0 : Kirigami.Units.smallSpacing",
    ),
    (
        "            : PlasmaCore.AppletPopup.AtScreenEdges | PlasmaCore.AppletPopup.AtPanelEdges",
        "            // Vanguard OS: and keep all four borders, so they are rounded all round.\n"
        "            : PlasmaCore.AppletPopup.Never",
    ),
]


def main(path: Path) -> int:
    text = path.read_text()
    missing = [old for old, _ in EDITS if text.count(old) != 1]
    if missing:
        print(f"::warning::{path}: Plasma's popup code has changed; menu bar popups open flush against the bar. "
              "Update build_files/floating-popups.py.")
        return 0
    for old, new in EDITS:
        text = text.replace(old, new)
    path.write_text(text)
    print("Menu bar popups float below the bar")
    return 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1])))
