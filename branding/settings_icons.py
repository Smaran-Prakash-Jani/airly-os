#!/usr/bin/python3
"""System Settings icons in one style, like a Mac's: a bold white symbol on a coloured tile.

Every System Settings page (and the category headers above them) shows one of these, so the list
reads as one family instead of a mix of tiles, white cards and bare objects. Colours follow what
the pages are about: blue for networks and accounts, red for notifications, pink for sound, green
for power, black for the desktop and windows, graphite for hardware and general settings.

The symbols are drawn here on a 24-unit grid with round strokes, about the weight of the Mac's
symbols. Writes system_files/usr/share/icons/Vanguard-Tiles/scalable/apps/<name>.svg next to the
core icons; the image build (mac-icons.py) puts them in place of MacTahoe's icons of the same
name, at every size.

    settings_icons.py            write the icons
    settings_icons.py --sheet    also write a preview sheet (needs rsvg-convert and Pillow)
"""
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "branding"))
from core_icons import CX, CY, ICONS as CORE, OUT, icon  # noqa: E402

W = "#fff"


def s(d: str, extra: str = "") -> str:
    """A stroked path (white, round ends); extra may set its own stroke-width."""
    width = "" if "stroke-width" in extra else ' stroke-width="2.1"'
    return f'<path d="{d}" fill="none" stroke="{W}"{width} stroke-linecap="round" stroke-linejoin="round"{extra}/>'


def f(d: str, extra: str = "") -> str:
    """A filled path."""
    return f'<path d="{d}" fill="{W}"{extra}/>'


def rect(x, y, w, h, r, fill=False, extra=""):
    if fill:
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{W}"{extra}/>'
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="none" stroke="{W}" '
            f'stroke-width="2.1" stroke-linejoin="round"{extra}/>')


def circle(cx, cy, r, fill=True, extra=""):
    if fill:
        return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{W}"{extra}/>'
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{W}" stroke-width="2.1"{extra}/>'


def gear_path(cx=12.0, cy=12.0, teeth=10, outer=10.0, inner=7.6, hole=3.4) -> str:
    points = []
    for i in range(teeth * 2):
        r = outer if i % 2 == 0 else inner
        for half in (-1, 1):
            a = (i + half * 0.30) * math.pi / teeth - math.pi / 2
            points.append(f"{cx + r * math.cos(a):.2f},{cy + r * math.sin(a):.2f}")
    ring = f"M{cx + hole},{cy} a{hole},{hole} 0 1,0 {-2 * hole},0 a{hole},{hole} 0 1,0 {2 * hole},0 Z"
    return "M" + " L".join(points) + " Z " + ring


FAINT = ' opacity="0.55"'

# Symbols on a 24 x 24 grid.
GLYPHS = {
    "display": rect(3, 4.5, 18, 12, 2) + s("M9 20h6 M12 16.5V20"),
    "display-sliders": rect(3, 4.5, 18, 12, 2) + s("M9 20h6 M12 16.5V20")
    + s("M7 8.5h10 M7 12.5h10", ' stroke-width="1.6"') + circle(10, 8.5, 1.5) + circle(14.5, 12.5, 1.5),
    "bell": f("M12 3.2c-3.3 0-5.6 2.5-5.6 5.8v3.6L4.6 15.6c-.4.7.1 1.4.9 1.4h13c.8 0 1.3-.7.9-1.4l-1.8-3V9"
              "c0-3.3-2.3-5.8-5.6-5.8z") + circle(12, 19.6, 1.9),
    "speaker": f("M3.5 9.2h3.6L12 5v14l-4.9-4.2H3.5z") + s("M15.2 9.2a4 4 0 0 1 0 5.6 M17.8 6.6a7.6 7.6 0 0 1 0 10.8"),
    "bluetooth": s("M7 7.5l10 9-5 4.5V3l5 4.5-10 9"),
    "globe": circle(12, 12, 9, False) + '<ellipse cx="12" cy="12" rx="3.8" ry="9" fill="none" stroke="#fff" stroke-width="2.1"/>'
    + s("M3 12h18 M4.6 7.5h14.8 M4.6 16.5h14.8", ' stroke-width="1.7"'),
    "power": rect(2.5, 7.5, 17, 9, 2.6) + rect(20.6, 10.3, 1.6, 3.4, 0.8, True)
    + f("M12.4 8.6 8.2 12.8h3.1l-.9 3.1 4.2-4.3h-3.1z"),
    "bolt": f("M13.4 2.5 5.6 13.6h5.3L9.9 21.5l8.4-11.4h-5.3z"),
    "user": circle(12, 8.2, 3.9) + f("M4.3 20.2c.4-4.1 3.7-6.6 7.7-6.6s7.3 2.5 7.7 6.6c0 .5-.4.8-.9.8H5.2c-.5 0-.9-.3-.9-.8z"),
    "keyboard": rect(2.5, 6, 19, 12, 2.4)
    + "".join(rect(x, y, 1.9, 1.7, 0.4, True) for y in (8.6, 11.3) for x in (5, 8, 11, 14, 17.1))
    + rect(7.5, 14.2, 9, 1.8, 0.6, True),
    "shortcut": rect(4, 4, 16, 16, 3.6) + f("M13 7 8.6 13h3.1l-.7 4 4.4-6h-3.1z"),
    "mouse": rect(6.5, 3, 11, 18, 5.5) + s("M12 3v6"),
    "trackpad": rect(3, 5, 18, 14, 2.6) + s("M3 14.5h18 M12 14.5V19"),
    "printer": s("M7 9V3.8h10V9") + rect(3.5, 9, 17, 8, 2.2) + rect(7, 14, 10, 6.5, 1)
    + circle(17.1, 11.7, 0.95),
    "accessibility": circle(12, 4.6, 1.9)
    + s("M5 8.6c2.4.8 4.6 1.2 7 1.2s4.6-.4 7-1.2 M12 9.8v4.6 M12 14.4l-3.4 6.6 M12 14.4l3.4 6.6"),
    "clock": circle(12, 12, 9, False) + s("M12 7v5l3.4 2.2"),
    "lock": rect(5, 10.6, 14, 10.4, 2.6, True) + s("M8.2 10.6V8a3.8 3.8 0 0 1 7.6 0v2.6"),
    "shield": s("M12 3 19 5.8v5.6c0 4.6-2.9 7.9-7 9.6-4.1-1.7-7-5-7-9.6V5.8z") + s("M9 12.2l2.2 2.2 4-4.2"),
    "window": rect(3, 4.5, 18, 15, 2.6) + s("M3 9h18") + circle(5.8, 6.75, 0.75) + circle(8, 6.75, 0.75)
    + circle(10.2, 6.75, 0.75),
    "desktops": rect(7.5, 3.5, 13.5, 10, 2, extra=FAINT) + rect(3, 9.5, 13.5, 11, 2),
    "switcher": rect(2.5, 7, 6.5, 10, 1.6, extra=FAINT) + rect(15, 7, 6.5, 10, 1.6, extra=FAINT)
    + rect(8, 4.5, 8, 15, 1.8, True),
    "sparkles": f("M11 2.5c.7 4.6 2.2 6.1 6.8 6.8-4.6.7-6.1 2.2-6.8 6.8-.7-4.6-2.2-6.1-6.8-6.8 4.6-.7 6.1-2.2 6.8-6.8z")
    + f("M18 13.5c.35 2.3 1.1 3.05 3.4 3.4-2.3.35-3.05 1.1-3.4 3.4-.35-2.3-1.1-3.05-3.4-3.4 2.3-.35 3.05-1.1 3.4-3.4z"),
    "motion": circle(16.2, 12, 4.4) + circle(8.8, 12, 2.9, extra=' opacity="0.65"') + circle(3.9, 12, 1.7, extra=' opacity="0.35"'),
    "drop": s("M12 3.4c3.4 4.3 6 7.6 6 11a6 6 0 0 1-12 0c0-3.4 2.6-6.7 6-11z")
    + f("M12 3.4c-3.4 4.3-6 7.6-6 11a6 6 0 0 0 6 6z"),
    "fonts": s("M3.4 18.6 8.6 5.4l5.2 13.2 M5.4 13.9h6.4", ' stroke-width="2.3"') + circle(17.4, 15.5, 2.9, False)
    + s("M20.3 12.3v6.3", ' stroke-width="2.3"'),
    "icons": "".join(rect(x, y, 7.6, 7.6, 2.2, True) for x in (3.4, 13) for y in (3.4, 13)),
    "appgrid": "".join(rect(x, y, 5, 5, 1.5, True) for x in (3, 9.5, 16) for y in (3, 9.5, 16)),
    "cursor": f("M6.5 3.2v15.4l4.1-3.8 2.6 5.9 2.6-1.1-2.6-5.8h5.6z", ' stroke="#fff" stroke-width="0.6" stroke-linejoin="round"'),
    "appearance": circle(12, 12, 8.6, False) + f("M12 3.4a8.6 8.6 0 0 0 0 17.2z"),
    "decorations": rect(3, 4.5, 18, 15, 2.6) + s("M3 10.6h18") + circle(6.4, 7.6, 1.25) + circle(9.4, 7.6, 1.25)
    + circle(12.4, 7.6, 1.25),
    "brush": f("M19.6 3.2c.6.6.6 1.5 0 2.1l-7.4 7.8-2.3-2.3 7.6-7.6c.6-.6 1.5-.6 2.1 0z")
    + f("M8.8 12.1l2.4 2.4c.1 2.9-2.1 5.3-5.4 5.6-1.3.1-2.5-.1-3.4-.5 1.3-.6 1.7-1.6 1.8-2.9.2-2.6 2.1-4.6 4.6-4.6z"),
    "layers": f("M12 3.5 21 8 12 12.5 3 8z") + s("M3 12l9 4.5 9-4.5 M3 16l9 4.5 9-4.5"),
    "play-frame": rect(3, 5, 18, 14, 2.6) + f("M10 9v6l5.2-3z"),
    "photo": rect(3, 5, 18, 14, 2.6) + f("M4.2 17.8l5.2-5.6 3.6 3.8 2.4-2.4 4.4 4.2z") + circle(15.4, 9.4, 1.7),
    "note": s("M9.6 17.4V6.4l9.4-2v11") + circle(7, 17.6, 2.6) + circle(16.4, 15.4, 2.6),
    "magnifier": circle(10.5, 10.5, 6.2, False) + s("M15.2 15.2l5.3 5.3", ' stroke-width="2.7"'),
    "doc-search": s("M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h4.5 M14 3l5 5v3 M14 3v5h5") + circle(16.3, 16.3, 2.9, False)
    + s("M18.4 18.4l2.4 2.4"),
    "doc": s("M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5") + s("M8.5 13h7 M8.5 16.5h5"),
    "at": circle(12, 12, 3.6, False) + s("M15.6 8.4v4.8c0 1.6 1 2.6 2.4 2.6 1.6 0 2.8-1.5 2.8-3.8a8.8 8.8 0 1 0-3.4 6.9"),
    "chat": s("M5 4.5h14a2 2 0 0 1 2 2v8.5a2 2 0 0 1-2 2h-7.5L7 20.5v-3.5H5a2 2 0 0 1-2-2V6.5a2 2 0 0 1 2-2z")
    + circle(8, 10.75, 1.15) + circle(12, 10.75, 1.15) + circle(16, 10.75, 1.15),
    "key": circle(7.8, 12, 3.8, False) + s("M11.6 12H21 M17.6 12v3.2 M20.6 12v2.4"),
    "remote": rect(3, 4.5, 18, 12, 2) + s("M9 20h6 M12 16.5V20") + s("M9.6 13l4.6-4.6 M10.8 8.4h3.4v3.4", ' stroke-width="1.8"'),
    "share": circle(6, 12, 2.5) + circle(17.5, 5.8, 2.5) + circle(17.5, 18.2, 2.5) + s("M8.2 10.8l7.1-3.8 M8.2 13.2l7.1 3.8"),
    "plug": s("M9 3v4.5 M15 3v4.5 M12 16.5V21") + s("M6.5 7.5h11v3.5a5.5 5.5 0 0 1-11 0z"),
    "moon": f("M14.6 3.3a8.8 8.8 0 1 0 6.1 13.6 7.3 7.3 0 0 1-6.1-13.6z"),
    "edges": rect(7, 7, 10, 10, 2, extra=FAINT)
    + s("M3 7.5V4.5A1.5 1.5 0 0 1 4.5 3h3 M16.5 3h3A1.5 1.5 0 0 1 21 4.5v3 M21 16.5v3a1.5 1.5 0 0 1-1.5 1.5h-3 "
        "M7.5 21h-3A1.5 1.5 0 0 1 3 19.5v-3"),
    "touch": circle(12, 12, 2.7) + circle(12, 12, 5.9, False, ' opacity="0.75"') + circle(12, 12, 9.2, False, ' opacity="0.4"'),
    "trackpad-gestures": rect(3, 5, 18, 14, 2.6) + circle(8.2, 9.9, 1.6) + circle(8.2, 14.1, 1.6)
    + s("M11.6 12h5 M15 10.2l1.8 1.8-1.8 1.8", ' stroke-width="1.7"'),
    "info": circle(12, 12, 9, False) + circle(12, 7.6, 1.35) + s("M12 11v6", ' stroke-width="2.4"'),
    "gestures": circle(8.5, 9.5, 2.5) + circle(15.5, 9.5, 2.5) + s("M4 17h16 M17 14l3 3-3 3"),
    "gamepad": s("M7.5 7h9a5 5 0 0 1 4.8 3.7l1 4.1c.6 2.3-2 4-3.9 2.5L16 15.5H8l-2.4 1.8C3.7 18.8 1.1 17.1 1.7 14.8"
                 "l1-4.1A5 5 0 0 1 7.5 7z") + s("M7.5 9.8v4 M5.5 11.8h4") + circle(16, 10.8, 1.15) + circle(18.2, 13, 1.15),
    "pen": s("M16.5 3.8l3.7 3.7L9 18.7l-4.8 1.1 1.1-4.8z M14.2 6.1l3.7 3.7"),
    "gear": f(gear_path(), ' fill-rule="evenodd"'),
    "cpu": rect(6, 6, 12, 12, 2) + rect(9, 9, 6, 6, 1, True)
    + s("M9 3v3 M12 3v3 M15 3v3 M9 18v3 M12 18v3 M15 18v3 M3 9h3 M3 12h3 M3 15h3 M18 9h3 M18 12h3 M18 15h3", ' stroke-width="1.7"'),
    "drive": rect(3, 6, 18, 12, 2.6) + s("M3 13h18") + circle(17, 15.5, 1.05),
    "login": rect(3.5, 3.5, 17, 17, 3.2) + circle(12, 10, 3) + f("M6.8 18.6c.6-2.6 2.7-4.3 5.2-4.3s4.6 1.7 5.2 4.3z"),
    "startup": s("M12 3v8 M7.2 6.2a7.5 7.5 0 1 0 9.6 0"),
    "services": rect(4, 3.8, 16, 4.8, 1.6) + rect(4, 9.6, 16, 4.8, 1.6) + rect(4, 15.4, 16, 4.8, 1.6)
    + circle(7.2, 6.2, 0.9) + circle(7.2, 12, 0.9) + circle(7.2, 17.8, 0.9),
    "multimedia": circle(12, 12, 9, False) + f("M9.6 7.6v8.8l7.2-4.4z"),
    "x": s("M6 5l12 14 M18 5L6 19", ' stroke-width="2.7"'),
    "update": s("M19.5 12a7.5 7.5 0 1 1-2.2-5.3 M19.5 3.8v4.8h-4.8") + s("M12 8.5v6.3 M9.3 12.3 12 15l2.7-2.7"),
    "smile": circle(12, 12, 9, False) + circle(9, 10, 1.25) + circle(15, 10, 1.25) + s("M8.3 14.2a4.6 4.6 0 0 0 7.4 0"),
    "phone": rect(7, 2.5, 10, 19, 2.4) + s("M10.8 18.5h2.4"),
    "spaces": rect(3, 3, 8, 8, 2, True) + rect(13, 3, 8, 8, 2) + rect(3, 13, 8, 8, 2) + rect(13, 13, 8, 8, 2, True),
}

# Tile colours, top to bottom.
COLOURS = {
    "blue": ("#3D9BFF", "#0A63E8"),
    "sky": ("#5BC8FA", "#1592E0"),
    "red": ("#FF6A5E", "#E5302A"),
    "pink": ("#FF5F87", "#E02D5C"),
    "green": ("#4CD965", "#1FA23B"),
    "teal": ("#3ED3C6", "#0E9F97"),
    "orange": ("#FFB547", "#FF7A00"),
    "yellow": ("#FFD95A", "#F2AC00"),
    "purple": ("#B57CFF", "#7F3FE3"),
    "indigo": ("#7A7EFF", "#4448D8"),
    "spectrum": ("#FF72C6", "#6A5CFF"),
    "graphite": ("#A2A3A9", "#67686E"),
    "black": ("#46464B", "#141416"),
}

ICONS = {
    # General
    "preferences-desktop": ("graphite", "gear"),
    "applications-all": ("indigo", "appgrid"),
    "preferences-desktop-default-applications": ("indigo", "appgrid"),
    "preferences-desktop-filetype-association": ("graphite", "doc"),
    "system-software-update": ("graphite", "update"),
    "ktip": ("graphite", "info"),
    "preferences-system-startup": ("graphite", "startup"),
    "preferences-system-session-services": ("graphite", "services"),
    "preferences-system-services": ("graphite", "services"),
    "preferences-other": ("graphite", "gear"),
    "xorg": ("graphite", "x"),
    # Appearance
    "preferences-desktop-theme-global": ("black", "appearance"),
    "preferences-desktop-theme": ("black", "appearance"),
    "preferences-desktop-color": ("spectrum", "drop"),
    "preferences-desktop-display-color": ("spectrum", "drop"),
    "preferences-desktop-font": ("black", "fonts"),
    "preferences-desktop-icons": ("blue", "icons"),
    "preferences-desktop-cursors": ("graphite", "cursor"),
    "preferences-desktop-theme-applications": ("orange", "brush"),
    "preferences-desktop-theme-windowdecorations": ("black", "decorations"),
    "preferences-desktop-plasma-theme": ("indigo", "layers"),
    "preferences-desktop-plasma": ("indigo", "layers"),
    "preferences-desktop-wallpaper": ("sky", "photo"),
    "preferences-system-splash": ("indigo", "play-frame"),
    "preferences-desktop-screensaver": ("teal", "play-frame"),
    "preferences-desktop-effects": ("purple", "sparkles"),
    "preferences-desktop-animations": ("purple", "motion"),
    "preferences-desktop-emoticons": ("yellow", "smile"),
    # Desktop and windows
    "preferences-system-windows": ("black", "window"),
    "preferences-system-windows-actions": ("black", "window"),
    "preferences-system-windows-behavior": ("black", "window"),
    "preferences-system-windows-move": ("black", "window"),
    "preferences-system-tabbox": ("black", "switcher"),
    "preferences-desktop-virtual": ("black", "desktops"),
    "preferences-desktop-activities": ("black", "spaces"),
    "preferences-desktop-gestures-screenedges": ("black", "edges"),
    # Notifications, sound, search
    "preferences-desktop-notification": ("red", "bell"),
    "preferences-desktop-notification-bell": ("red", "bell"),
    "preferences-desktop-sound": ("pink", "speaker"),
    "preferences-desktop-multimedia": ("pink", "multimedia"),
    "preferences-desktop-search": ("graphite", "magnifier"),
    "plasma-search": ("graphite", "magnifier"),
    "krunner": ("graphite", "magnifier"),
    "preferences-desktop-baloo": ("graphite", "doc-search"),
    "preferences-web-browser-shortcuts": ("graphite", "globe"),
    # Screens
    "preferences-desktop-display": ("blue", "display"),
    "preferences-desktop-display-randr": ("blue", "display"),
    "preferences-desktop-display-advanced": ("blue", "display-sliders"),
    "preferences-desktop-display-nightcolor": ("orange", "moon"),
    # Input and hardware
    "preferences-desktop-peripherals": ("graphite", "keyboard"),
    "preferences-desktop-keyboard": ("graphite", "keyboard"),
    "preferences-desktop-keyboard-shortcut": ("graphite", "shortcut"),
    "preferences-desktop-mouse": ("graphite", "mouse"),
    "preferences-desktop-touchpad": ("graphite", "trackpad"),
    "preferences-desktop-touchscreen": ("graphite", "touch"),
    "preferences-desktop-gestures-touch": ("graphite", "gestures"),
    "preferences-desktop-gestures-trackpad": ("graphite", "trackpad-gestures"),
    "preferences-desktop-tablet": ("graphite", "pen"),
    "preferences-desktop-gaming": ("teal", "gamepad"),
    "preferences-desktop-thunderbolt": ("graphite", "bolt"),
    "preferences-devices-printer": ("graphite", "printer"),
    "preferences-devices-cpu": ("graphite", "cpu"),
    "preferences-system-disks": ("graphite", "drive"),
    "preferences-smart-status": ("graphite", "drive"),
    "preferences-desktop-accessibility": ("blue", "accessibility"),
    "preferences-system-power-management": ("green", "power"),
    # Networks, devices, accounts
    "preferences-system-network": ("blue", "globe"),
    "preferences-system-network-connection": ("blue", "globe"),
    "preferences-system-network-proxy": ("blue", "plug"),
    "preferences-system-network-sharing": ("blue", "share"),
    "preferences-system-network-remote": ("blue", "remote"),
    "preferences-system-bluetooth": ("blue", "bluetooth"),
    "preferences-online-accounts": ("blue", "at"),
    "preferences-kde-connect": ("sky", "phone"),
    "preferences-desktop-user": ("blue", "user"),
    "preferences-system-users": ("blue", "user"),
    "preferences-system-login": ("blue", "login"),
    # Region, time
    "preferences-desktop-locale": ("sky", "globe"),
    "preferences-system-time": ("graphite", "clock"),
    # Privacy and security
    "preferences-security": ("blue", "shield"),
    "preferences-desktop-user-password": ("black", "lock"),
    "preferences-desktop-cryptography": ("graphite", "key"),
    "kwalletmanager": ("graphite", "key"),
    "preferences-desktop-feedback": ("blue", "chat"),
}

GLYPH_SIZE = 30  # of the 64-unit icon; about the share of a Mac's System Settings symbols


def settings_icon(colour: str, glyph: str) -> str:
    top, bottom = COLOURS[colour]
    k = GLYPH_SIZE / 24
    x, y = CX - GLYPH_SIZE / 2, CY - GLYPH_SIZE / 2
    art = GLYPHS[glyph]
    # The symbol as a piece of glass: a soft shadow under it, as if it sits a little above the
    # tile, and a little of the tile's colour showing through towards its foot.
    fade = (f'<linearGradient id="vg-fade" gradientUnits="userSpaceOnUse" x1="0" y1="{y:.2f}" x2="0" '
            f'y2="{y + GLYPH_SIZE:.2f}"><stop offset="0" stop-color="#fff"/>'
            f'<stop offset="1" stop-color="#fff" stop-opacity="0.8"/></linearGradient>'
            f'<mask id="vg-glyph" maskUnits="userSpaceOnUse" x="0" y="0" width="64" height="64">'
            f'<rect width="64" height="64" fill="url(#vg-fade)"/></mask>')
    return icon(top, bottom, f'''<g opacity="0.3" filter="url(#vg-piece-shadow)"><g transform="translate({x:.2f},{y + 1.2:.2f}) scale({k:.4f})">{art.replace(W, "#000")}</g></g>
  <g mask="url(#vg-glyph)"><g transform="translate({x:.2f},{y:.2f}) scale({k:.4f})">{art}</g></g>''', fade)


def sheet(path: Path) -> None:
    import io
    import subprocess

    from PIL import Image, ImageDraw

    names = list(ICONS)
    cols, cell = 10, 112
    rows = (len(names) + cols - 1) // cols
    image = Image.new("RGBA", (cols * cell, rows * (cell + 14)), (238, 238, 242, 255))
    draw = ImageDraw.Draw(image)
    for i, name in enumerate(names):
        png = subprocess.run(["rsvg-convert", "-w", "88", "-h", "88", str(OUT / f"{name}.svg")],
                             capture_output=True, check=True).stdout
        x, y = (i % cols) * cell, (i // cols) * (cell + 14)
        image.alpha_composite(Image.open(io.BytesIO(png)).convert("RGBA"), (x + 12, y + 4))
        draw.text((x + 4, y + 94), name.replace("preferences-", "")[:20], fill=(40, 40, 40))
    image.save(path)


if __name__ == "__main__":
    # The core icons and their links (preferences-system is the System Settings gear) are
    # core_icons.py's; drawing over one here would break its link.
    core = set(CORE) | {alias for _, aliases in CORE.values() for alias in aliases}
    if core & set(ICONS):
        sys.exit(f"also drawn by core_icons.py: {', '.join(sorted(core & set(ICONS)))}")
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (colour, glyph) in ICONS.items():
        (OUT / f"{name}.svg").write_text(settings_icon(colour, glyph))
    print(f"wrote {len(ICONS)} System Settings icons")
    if "--sheet" in sys.argv:
        sheet(Path(sys.argv[sys.argv.index("--sheet") + 1]) if len(sys.argv) > sys.argv.index("--sheet") + 1
              else ROOT / "settings-icons.png")
