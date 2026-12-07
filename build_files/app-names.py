#!/usr/bin/python3
"""Gives the core apps plain names, like a Mac: Files, Terminal and App Store.

Sets the app's Name in the [Desktop Entry] group, English translations included, so the dock,
Launchpad, search and the menu bar show the plain name; the app's actions keep theirs. The KDE
name is added to the Keywords, so searching for "Dolphin" still finds Files. Other languages
keep their own names. Stops with an error if an entry or its Name is missing, so the build
never ships half-renamed.

    app-names.py /usr/share/applications
"""
import sys
from pathlib import Path

NAMES = {
    "org.kde.dolphin.desktop": "Files",
    "org.kde.konsole.desktop": "Terminal",
    "org.kde.discover.desktop": "App Store",
}


def key_of(line: str) -> str:
    return line.split("=", 1)[0].strip()


def rename(path: Path, name: str) -> None:
    lines = path.read_text(encoding="utf-8").splitlines()
    start = lines.index("[Desktop Entry]")
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("[")), len(lines))
    entry = range(start + 1, end)

    names = [i for i in entry if key_of(lines[i]) == "Name"]
    if not names:
        sys.exit(f"{path}: no Name in [Desktop Entry]")
    old = lines[names[0]].split("=", 1)[1].strip()

    keywords = [i for i in entry if key_of(lines[i]) == "Keywords" or key_of(lines[i]).startswith("Keywords[en")]
    for i in entry:
        key = key_of(lines[i])
        if key == "Name" or key.startswith("Name[en"):
            lines[i] = f"{key}={name}"
    for i in keywords:
        value = lines[i].split("=", 1)[1].strip()
        if old.lower() not in value.lower().split(";"):
            value = value + ("" if value.endswith(";") or not value else ";") + old + ";"
        lines[i] = f"{key_of(lines[i])}={value}"
    if not keywords:
        lines.insert(names[0] + 1, f"Keywords={old};")

    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    folder = Path(sys.argv[1])
    for file, name in NAMES.items():
        path = folder / file
        if not path.is_file():
            sys.exit(f"{path}: missing")
        rename(path, name)


if __name__ == "__main__":
    main()
