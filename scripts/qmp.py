#!/usr/bin/env python3
"""Drive a Vanguard OS test VM started by scripts/vm.sh with QMP=<socket>.

    scripts/qmp.py <socket> shot out.png             screenshot of the VM's screen
    scripts/qmp.py <socket> keys ctrl-alt-t           press keys together (QEMU key names)
    scripts/qmp.py <socket> type "hello world"        type text (US layout)
    scripts/qmp.py <socket> click X Y [right]         click at screen pixel X,Y
    scripts/qmp.py <socket> move X Y                  move the pointer
    scripts/qmp.py <socket> drag X1 Y1 X2 Y2 [steps]  drag with the left button
    scripts/qmp.py <socket> raw '{"execute": ...}'    any QMP command
Screen size for pointer maths: RES environment variable (default 2560x1600).
"""
import json
import os
import socket
import sys
import time

SHIFTED = {
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
    "_": "minus", "+": "equal", "{": "bracket_left", "}": "bracket_right", "|": "backslash",
    ":": "semicolon", '"': "apostrophe", "~": "grave_accent", "<": "comma", ">": "dot", "?": "slash",
}
PLAIN = {
    " ": "spc", "-": "minus", "=": "equal", "[": "bracket_left", "]": "bracket_right", "\\": "backslash",
    ";": "semicolon", "'": "apostrophe", "`": "grave_accent", ",": "comma", ".": "dot", "/": "slash",
    "\n": "ret", "\t": "tab",
}


class QMP:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(path)
        self.file = self.sock.makefile("rw")
        self._read()  # greeting
        self.cmd("qmp_capabilities")

    def _read(self):
        while True:
            line = self.file.readline()
            if not line:
                raise SystemExit("QMP connection closed")
            message = json.loads(line)
            if "event" not in message:
                return message

    def cmd(self, name, **arguments):
        request = {"execute": name}
        if arguments:
            request["arguments"] = arguments
        self.file.write(json.dumps(request) + "\n")
        self.file.flush()
        reply = self._read()
        if "error" in reply:
            raise SystemExit(f"{name}: {reply['error']}")
        return reply.get("return")

    def keys(self, names, hold_ms=60):
        self.cmd("send-key", keys=[{"type": "qcode", "data": n} for n in names], **{"hold-time": hold_ms})

    def type(self, text):
        for ch in text:
            if ch.isalpha() and ch.isupper():
                self.keys(["shift", ch.lower()])
            elif ch.isalnum():
                self.keys([ch])
            elif ch in SHIFTED:
                self.keys(["shift", SHIFTED[ch]])
            elif ch in PLAIN:
                self.keys([PLAIN[ch]])
            time.sleep(0.02)

    def _abs(self, x, y):
        width, height = (int(v) for v in os.environ.get("RES", "2560x1600").split("x"))
        return [
            {"type": "abs", "data": {"axis": "x", "value": int(x * 32767 / (width - 1))}},
            {"type": "abs", "data": {"axis": "y", "value": int(y * 32767 / (height - 1))}},
        ]

    def move(self, x, y):
        self.cmd("input-send-event", events=self._abs(x, y))

    def button(self, down, which="left"):
        self.cmd("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": which}}])

    def click(self, x, y, which="left"):
        self.move(x, y)
        time.sleep(0.08)
        self.button(True, which)
        time.sleep(0.06)
        self.button(False, which)

    def drag(self, x1, y1, x2, y2, steps=30):
        self.move(x1, y1)
        time.sleep(0.1)
        self.button(True)
        for i in range(1, steps + 1):
            self.move(x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps)
            time.sleep(1 / 60)
        self.button(False)


def main(argv):
    if len(argv) < 3:
        raise SystemExit(__doc__)
    qmp = QMP(argv[1])
    action, args = argv[2], argv[3:]
    if action == "shot":
        out = os.path.abspath(args[0])
        qmp.cmd("screendump", filename=out, format="png")
        print(out)
    elif action == "keys":
        qmp.keys(args[0].split("-"))
    elif action == "type":
        qmp.type(args[0])
    elif action == "click":
        qmp.click(float(args[0]), float(args[1]), args[2] if len(args) > 2 else "left")
    elif action == "move":
        qmp.move(float(args[0]), float(args[1]))
    elif action == "drag":
        qmp.drag(*(float(a) for a in args[:4]), steps=int(args[4]) if len(args) > 4 else 30)
    elif action == "raw":
        request = json.loads(args[0])
        print(json.dumps(qmp.cmd(request["execute"], **request.get("arguments", {})), indent=2))
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
