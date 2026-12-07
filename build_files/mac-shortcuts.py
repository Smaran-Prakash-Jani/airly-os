#!/usr/bin/python3
"""Adds the Mac's screenshot keys to Spectacle's default shortcuts (Meta is the Command key).

    Meta+Shift+3   the whole screen
    Meta+Shift+4   an area you select
    Meta+Shift+5   Spectacle's window, to pick a capture or a recording

KDE takes default global shortcuts from the X-KDE-Shortcuts lines of an app's .desktop file, so
they are added there; Spectacle's own keys (Print...) stay. KWin matches the character a key
types, so with Shift held the shortcuts are written as the characters Shift+3, 4 and 5 type on
US-style keyboards (#, $ and %); other layouts can set them in System Settings. Stops with an
error if Spectacle renames an action, so the build never ships without them.

    mac-shortcuts.py /usr/share/applications/org.kde.spectacle.desktop
"""
import sys
from pathlib import Path

ADD = {
    "Desktop Action FullScreenScreenShot": "Meta+#",          # Meta+Shift+3
    "Desktop Action RectangularRegionScreenShot": "Meta+$",   # Meta+Shift+4
    "Desktop Action OpenWithoutScreenshot": "Meta+%",         # Meta+Shift+5
}


def main(path: Path) -> None:
    lines = path.read_text().splitlines()
    sections: dict[str, tuple[int, int]] = {}  # name -> (first line, end) of each [section]
    current, start = None, 0
    for i, line in enumerate(lines + ["[end]"]):
        if line.startswith("[") and line.rstrip().endswith("]"):
            if current is not None:
                sections[current] = (start, i)
            current, start = line.strip()[1:-1], i
    for name, key in ADD.items():
        if name not in sections:
            sys.exit(f"{path}: no [{name}] section")
    # Edit from the bottom up, so the line numbers of earlier sections stay valid.
    for name, key in sorted(ADD.items(), key=lambda item: -sections[item[0]][0]):
        first, end = sections[name]
        for i in range(first + 1, end):
            if lines[i].startswith("X-KDE-Shortcuts="):
                keys = [k for k in lines[i].split("=", 1)[1].split(",") if k]
                if key not in keys:
                    lines[i] = "X-KDE-Shortcuts=" + ",".join(keys + [key])
                break
        else:
            last = end
            while last > first + 1 and not lines[last - 1].strip():
                last -= 1
            lines.insert(last, f"X-KDE-Shortcuts={key}")
    path.write_text("\n".join(lines) + "\n")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
