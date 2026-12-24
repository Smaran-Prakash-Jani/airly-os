#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 Airly OS
"""Finds QML objects that set a property whole and also in part, such as "font: x" with
"font.bold: true". Qt refuses to load such a file ("Property has already been assigned a value"),
but its syntax is fine, so qmlformat lets it through. Usage: check-qml.py FOLDER..."""

import pathlib
import re
import sys

TOKEN = re.compile(r"[{}]|(?:^|(?<=[;{\s]))([a-z]\w*(?:\.[a-z]\w*)?)\s*:")


def check(path):
    problems = 0
    objects = [{}]
    text = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group().count("\n"), path.read_text(), flags=re.S)
    for number, line in enumerate(text.split("\n"), 1):
        line = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', '""', line)
        for token in TOKEN.finditer(re.sub(r"//.*", "", line)):
            if token.group() == "{":
                objects.append({})
            elif token.group() == "}":
                if len(objects) > 1:
                    objects.pop()
            else:
                name, seen = token.group(1), objects[-1]
                whole = name.split(".")[0]
                other = next((n for n in seen if n != name and (n == whole or name == whole and n.startswith(whole + "."))), None)
                if other and whole in ("font", "icon", "border", "anchors"):
                    print(f"::error file={path},line={number}::{name} is set here and {other} on line {seen[other]}: the file won't load")
                    problems += 1
                seen[name] = number
    return problems


files = [file for folder in sys.argv[1:] for file in sorted(pathlib.Path(folder).rglob("*.qml"))]
sys.exit(1 if sum(map(check, files)) else 0)
