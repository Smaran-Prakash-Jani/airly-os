#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 Airly OS
"""Builds the Airly look for GTK apps (Firefox, GNOME apps...) from the Airly colour schemes.

    gtk-theme.py <adw-gtk3 theme folder> <colour schemes folder> <themes folder> <airly gtk folder>

GTK apps get the colours of Airly's own apps and the traffic-light window buttons of its title
bars (components/decoration), in light and dark, so that a GTK window looks like the rest and
Liquid Clear sees through it too (it keys out the colour scheme's window colour).

- <themes folder>/Airly: a GTK 3 theme, adw-gtk3 (LGPL-2.1, by its authors; a GTK 3 port of
  GNOME's libadwaita look) with the Airly colours and buttons on top: gtk.css for light and
  gtk-dark.css for dark, which GTK swaps by itself when the look changes. Its gtk-4.0 folder is
  adw-gtk3's own, for GTK 4 apps that don't use libadwaita.
- <airly gtk folder>/gtk4.css: GTK 4 apps made with libadwaita (most GNOME apps) ignore themes
  and read only the user's stylesheet, so the Airly colours and buttons for them go there, light
  and dark each in its own @media block (GTK 4.20 and later; older GTK ignores both and keeps
  libadwaita's own colours). The login script copies it to ~/.config/gtk-4.0/airly.css.
- <airly gtk folder>/firefox.css: Firefox draws its own window buttons, so it gets the traffic
  lights from this stylesheet, which the login script puts in each Firefox profile.
- <airly gtk folder>/gtk3.css: the accent colour picked in Appearance, for GTK 3 apps. KDE writes
  it into ~/.config/gtk-3.0/colors.css as theme_selected_bg_color_breeze; gtk4.css takes it too.

(Both stylesheets are read once when an app starts; the theme's light and dark halves and the
@media blocks follow light and dark at once, the accent from KDE at the app's next start.)
"""
import configparser
import hashlib
import shutil
import sys
from pathlib import Path

adw, schemes, themes, out = (Path(arg) for arg in sys.argv[1:5])


def colours(name: str) -> dict:
    """A KDE colour scheme's groups, each colour as #rrggbb."""
    config = configparser.ConfigParser(interpolation=None)
    config.optionxform = str
    if not config.read(schemes / f"{name}.colors"):
        sys.exit(f"gtk-theme.py: no colour scheme {name}")
    result = {}
    for group in ("Window", "View", "Button", "Selection"):
        section = config[f"Colors:{group}"]
        result[group] = {key: "#%02x%02x%02x" % tuple(int(part) for part in value.split(",")[:3])
                         for key, value in section.items()}
    return result


def palette(scheme: dict) -> dict:
    """libadwaita's colour names, from the scheme. The header bar and sidebars take the window's
    colour, as Airly's title bars and its apps' toolbars do (one surface); cards and popovers the
    button colour, a little lighter than the window in light and dark alike."""
    window, view, button, selection = (scheme[group] for group in ("Window", "View", "Button", "Selection"))
    names = {
        "window": (window, "Background"), "view": (view, "Background"), "headerbar": (window, "Background"),
        "sidebar": (window, "Background"), "secondary_sidebar": (window, "Background"),
        "card": (button, "Background"), "dialog": (window, "Background"), "popover": (button, "Background"),
        "thumbnail": (button, "Background"),
    }
    result = {}
    for name, (group, _) in names.items():
        result[f"{name}_bg_color"] = group["BackgroundNormal"]
        result[f"{name}_fg_color"] = group["ForegroundNormal"]
    for name in ("headerbar", "sidebar", "secondary_sidebar"):
        result[f"{name}_backdrop_color"] = window["BackgroundNormal"]
    result["accent_bg_color"] = selection["BackgroundNormal"]
    result["accent_fg_color"] = selection["ForegroundNormal"]
    result["accent_color"] = view["ForegroundLink"]
    result["destructive_color"] = view["ForegroundNegative"]
    result["error_color"] = view["ForegroundNegative"]
    result["warning_color"] = view["ForegroundNeutral"]
    result["success_color"] = view["ForegroundPositive"]
    return result


# The traffic lights, as components/decoration/src/metrics.h draws them: a 12 px circle in a 20 px
# slot, a darker ring, a glyph while the pointer is over the buttons, darker while pressed, and
# grey in a window that isn't the active one.
LIGHTS = {
    "close": ("#ff5f57", "#e2463f", "#d8504a", "#bf3b35"),
    "minimize": ("#febc2e", "#e1a116", "#d79f27", "#be8813"),
    "maximize": ("#28c840", "#14ae2b", "#22a936", "#119324"),
}
GREY = {"light": ("#dcdcdb", "#c6c6c5"), "dark": ("#4c4c50", "#3c3c40")}
GLYPHS = {
    # Drawn at twice the size they're shown, so they stay sharp at a scale of 2.
    "close": '<path d="M3.4 3.4 8.6 8.6M3.4 8.6 8.6 3.4" fill="none" stroke="#4d0000" stroke-opacity=".78" '
             'stroke-width="1.3" stroke-linecap="round"/>',
    "minimize": '<path d="M2.8 6h6.4" fill="none" stroke="#995700" stroke-opacity=".82" stroke-width="1.3" '
                'stroke-linecap="round"/>',
    # Two right triangles on the diagonal, square corners outwards: full screen, as on a Mac.
    "maximize": '<path d="M2.5 2.5h5l-5 5zM9.5 9.5h-5l5-5z" fill="#006500" fill-opacity=".82"/>',
}


def glyph_files(folder: Path) -> None:
    folder.mkdir(parents=True, exist_ok=True)
    for name, body in GLYPHS.items():
        (folder / f"{name}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 12 12">{body}</svg>\n')


def gtk3_buttons(variant: str) -> str:
    """GTK 3 draws a 16 px icon in each window button, so the circle is a gradient on a 16 px
    button (2 px either side makes the 20 px slot) and the icon is made invisible. GTK 3 gives no
    hover state to the box around the buttons, so the glyph shows on the one under the pointer
    (GTK 4 apps and Firefox show all three)."""
    def circle(fill: str, ring: str) -> str:
        return (f"radial-gradient(circle closest-side, {fill} 5.1px, {ring} 5.5px, {ring} 5.6px, "
                f"alpha({ring}, 0) 6px)")
    grey = circle(*GREY[variant])
    rules = ["""/* Window buttons: the traffic lights of Airly's own title bars. */
headerbar button.titlebutton.close, headerbar button.titlebutton.minimize, headerbar button.titlebutton.maximize,
.titlebar button.titlebutton.close, .titlebar button.titlebutton.minimize, .titlebar button.titlebutton.maximize {
  min-width: 16px; min-height: 16px; padding: 0; margin: 0 2px;
  border: none; border-radius: 0; outline: none; box-shadow: none; text-shadow: none; -gtk-icon-shadow: none;
  color: transparent; background-color: transparent;
  background-repeat: no-repeat; background-position: center; background-size: auto;
}
headerbar button.titlebutton.close image, headerbar button.titlebutton.minimize image, headerbar button.titlebutton.maximize image,
.titlebar button.titlebutton.close image, .titlebar button.titlebutton.minimize image, .titlebar button.titlebutton.maximize image {
  color: transparent; -gtk-icon-shadow: none;
}"""]
    for name, (fill, ring, pressed, pressed_ring) in LIGHTS.items():
        button = f"button.titlebutton.{name}"
        scopes = ("headerbar", ".titlebar")
        def own(*states: str) -> str:
            return ", ".join(f"{scope} {button}{state}" for scope in scopes for state in states)
        glyph = f'url("airly/{name}.svg")'
        # Each later rule outweighs the ones before it: plain, inactive window, pointer over the
        # button (in an inactive window too, as on a Mac), pressed.
        rules.append(f"{own('')} {{ background-image: {circle(fill, ring)}; }}")
        rules.append(f"{own(':backdrop')} {{ background-image: {grey}; }}")
        rules.append(f"{own(':hover', ':backdrop:hover')} "
                     f"{{ background-image: {glyph}, {circle(fill, ring)}; background-size: 12px 12px, auto; }}")
        rules.append(f"{own(':active', ':backdrop:active')} "
                     f"{{ background-image: {glyph}, {circle(pressed, pressed_ring)}; background-size: 12px 12px, auto; }}")
    return "\n".join(rules) + "\n"


def gtk3_theme(variant: str, scheme: dict) -> str:
    base = "adw/gtk-dark.css" if variant == "dark" else "adw/gtk.css"
    lines = [f"/* Airly, {variant}: adw-gtk3 with the Airly colours and window buttons (build_files/gtk-theme.py). */",
             f'@import url("{base}");', ""]
    lines += [f"@define-color {name} {value};" for name, value in palette(scheme).items()]
    return "\n".join(lines) + "\n\n" + gtk3_buttons(variant)


def gtk4_sheet(light: dict, dark: dict) -> str:
    """GTK 4 weighs a rule in an @media block by where it stands, so every rule for a state (an
    inactive window, the pointer over the buttons, pressed) comes after the plain ones."""
    def colours_block(variant: str, scheme: dict) -> str:
        values = "\n".join(f"    --{name.replace('_', '-')}: {value};" for name, value in palette(scheme).items()
                           if name != "accent_color")  # libadwaita works it out from the accent
        return f"@media (prefers-color-scheme: {variant}) {{\n  :root {{\n{values}\n  }}\n}}\n"

    def grey_block(variant: str) -> str:
        fill, ring = GREY[variant]
        selectors = ",\n  ".join(f"windowcontrols > button.{name}:backdrop > image" for name in LIGHTS)
        return (f"@media (prefers-color-scheme: {variant}) {{\n  {selectors} {{ background-color: {fill}; "
                f"box-shadow: inset 0 0 0 0.6px {ring}; }}\n}}\n")

    # What fades in an inactive window: the title and what sits in a header bar's start and end
    # boxes, but not the window buttons. Two layouts: GTK's header bar (box > box.start) and
    # libadwaita's (box > widget > box.start).
    inside = ["windowhandle > box > *:not(.start):not(.end):not(widget)",
              "windowhandle > box > widget > *:not(.start):not(.end)",
              "windowhandle > box > .start > *:not(windowcontrols)",
              "windowhandle > box > .end > *:not(windowcontrols)",
              "windowhandle > box > widget > .start > *:not(windowcontrols)",
              "windowhandle > box > widget > .end > *:not(windowcontrols)"]
    fade = ",\n".join([f"headerbar:backdrop > {part}" for part in inside] +
                      [f"toolbarview > {bar}:backdrop > windowhandle > box > *:not(headerbar)" for bar in (".top-bar", ".bottom-bar")])

    def each(template: str) -> str:
        return "\n".join(template.format(name=name, fill=fill, ring=ring, pressed=pressed, pressed_ring=pressed_ring)
                         for name, (fill, ring, pressed, pressed_ring) in LIGHTS.items())

    return f"""/* Airly for GTK 4 apps (build_files/gtk-theme.py): libadwaita apps ignore GTK themes, so the
   Airly colours and the traffic-light window buttons of its title bars come from here. */

{colours_block("light", light)}
{colours_block("dark", dark)}
/* The accent colour picked in Appearance, as KDE writes it for GTK (colors.css). */
:root {{
  --accent-bg-color: @theme_selected_bg_color_breeze;
  --accent-fg-color: @theme_selected_fg_color_breeze;
}}

/* An inactive window's header bar fades by half, as libadwaita has it, but not its window
   buttons: they turn a solid grey, as on a Mac. libadwaita fades the whole bar (a header bar, or
   a toolbar view's top and bottom bars); here the fade moves onto what's in it. */
headerbar:backdrop > windowhandle,
toolbarview > .top-bar:backdrop > windowhandle,
toolbarview > .bottom-bar:backdrop > windowhandle {{ filter: none; }}
{fade} {{ filter: opacity(0.5); transition: filter 200ms ease-out; }}

/* Window buttons: a 12 px circle in a 20 px slot. */
windowcontrols {{ border-spacing: 0; }}
windowcontrols > button {{
  min-width: 20px; min-height: 20px; padding: 0; margin: 0;
  border: none; outline: none; box-shadow: none; background: none;
}}
windowcontrols > button > image {{
  -gtk-icon-size: 12px; min-width: 12px; min-height: 12px; padding: 0; margin: 0;
  border-radius: 9999px; color: transparent; -gtk-icon-shadow: none;
  background-image: none; background-repeat: no-repeat; background-position: center; background-size: 12px 12px;
}}
{each("windowcontrols > button.{name} > image {{ background-color: {fill}; box-shadow: inset 0 0 0 0.6px {ring}; }}")}

/* Grey in an inactive window. */
{grey_block("light")}
{grey_block("dark")}
/* A glyph while the pointer is over the buttons; coloured again then in an inactive window, as
   on a Mac; darker while pressed. */
{each('windowcontrols:hover > button.{name} > image {{ background-image: url("airly/{name}.svg"); }}')}
{each("windowcontrols:hover > button.{name}:backdrop > image {{ background-color: {fill}; box-shadow: inset 0 0 0 0.6px {ring}; }}")}
{each("windowcontrols > button.{name}:active > image {{ background-color: {pressed}; box-shadow: inset 0 0 0 0.6px {pressed_ring}; }}")}
"""


def under(colour: str, background: str, opacity: float) -> str:
    """The colour that, drawn at this opacity over the background, shows as the given colour."""
    def channels(value: str) -> list:
        return [int(value[i:i + 2], 16) for i in (1, 3, 5)]
    mixed = [round(min(255, max(0, (c - (1 - opacity) * b) / opacity))) for c, b in zip(channels(colour), channels(background))]
    return "#%02x%02x%02x" % tuple(mixed)


def firefox_sheet(light: dict, dark: dict) -> str:
    """Firefox draws its own window buttons (not GTK's), so it gets them from a stylesheet in its
    profile (the login script puts it there; a policy lets Firefox read it). Firefox fades its
    whole title bar to 75% in an inactive window, so the grey there is drawn darker, to show as
    the grey of Airly's title bars once faded."""
    rules = ["""/* Airly (build_files/gtk-theme.py): Firefox's window buttons as the traffic lights of Airly's
   title bars. The login script keeps this file up to date; userChrome.css only imports it. */
.titlebar-buttonbox { gap: 0 !important; }
.titlebar-button {
  appearance: none !important; padding: 0 4px !important; margin: 0 !important;
  border: none !important; box-shadow: none !important; background: none !important;
}
.titlebar-button > .toolbarbutton-icon {
  width: 12px !important; height: 12px !important; padding: 0 !important; margin: 0 !important;
  border-radius: 50% !important; list-style-image: none !important; stroke: none !important; fill: none !important;
  background-image: none !important; background-repeat: no-repeat !important; background-position: center !important;
  background-size: 12px 12px !important; transition: none !important;
}"""]
    buttons = {"close": ".titlebar-close", "minimize": ".titlebar-min", "maximize": ".titlebar-max, .titlebar-restore"}
    for name, (fill, ring, pressed, pressed_ring) in LIGHTS.items():
        def icon(prefix: str = "", state: str = "") -> str:
            return ", ".join(f"{prefix}{button.strip()}{state} > .toolbarbutton-icon" for button in buttons[name].split(","))
        rules.append(f"{icon()} {{ background-color: {fill} !important; box-shadow: inset 0 0 0 0.6px {ring} !important; }}")
        rules.append(f"{icon('.titlebar-buttonbox:hover ')} {{ background-image: url(\"airly/{name}.svg\") !important; }}")
        rules.append(f"{icon('', ':active')} {{ background-color: {pressed} !important; box-shadow: inset 0 0 0 0.6px {pressed_ring} !important; }}")
    inactive = ":root:-moz-window-inactive .titlebar-buttonbox:not(:hover) .titlebar-button > .toolbarbutton-icon"
    def grey(variant: str, scheme: dict) -> str:
        window = scheme["Window"]["BackgroundNormal"]
        fill, ring = (under(colour, window, 0.75) for colour in GREY[variant])
        return f"{inactive} {{ background-color: {fill} !important; box-shadow: inset 0 0 0 0.6px {ring} !important; }}"
    rules.append(grey("light", light))
    rules.append(f"@media (prefers-color-scheme: dark) {{\n  {grey('dark', dark)}\n}}")
    return "\n".join(rules) + "\n"


light, dark = colours("AirlyLight"), colours("AirlyDark")

# The GTK 3 theme.
theme = themes / "Airly"
shutil.rmtree(theme, ignore_errors=True)
(theme / "gtk-3.0").mkdir(parents=True)
shutil.copytree(adw / "gtk-3.0", theme / "gtk-3.0" / "adw", ignore=shutil.ignore_patterns("thumbnail.png"))
shutil.copytree(adw / "gtk-4.0", theme / "gtk-4.0")
glyph_files(theme / "gtk-3.0" / "airly")
(theme / "gtk-3.0" / "gtk.css").write_text(gtk3_theme("light", light))
(theme / "gtk-3.0" / "gtk-dark.css").write_text(gtk3_theme("dark", dark))
licence = next(iter(sorted(Path("/usr/share/licenses").glob("adw-gtk3*/*"))), None)
if licence:
    shutil.copy(licence, theme / "LICENSE.adw-gtk3")
(theme / "index.theme").write_text("""[Desktop Entry]
Type=X-GNOME-Metatheme
Name=Airly
Comment=The Airly OS look for GTK apps, made from adw-gtk3
Encoding=UTF-8

[X-GNOME-Metatheme]
GtkTheme=Airly
""")

# The stylesheets the login script copies into each user's GTK settings.
out.mkdir(parents=True, exist_ok=True)
(out / "gtk4.css").write_text(gtk4_sheet(light, dark))
(out / "firefox.css").write_text(firefox_sheet(light, dark))
glyph_files(out / "airly")
(out / "gtk3.css").write_text("""/* The accent colour picked in Appearance, as KDE writes it for GTK (colors.css). */
@define-color accent_bg_color @theme_selected_bg_color_breeze;
@define-color accent_fg_color @theme_selected_fg_color_breeze;
@define-color accent_color @link_color_breeze;
""")

# A fingerprint of the theme, so the login script knows when its copy for Flatpak apps is old.
digest = hashlib.sha256()
for path in sorted(theme.rglob("*")):
    if path.is_file():
        digest.update(str(path.relative_to(theme)).encode() + b"\0" + path.read_bytes())
(theme / "airly-stamp").write_text(digest.hexdigest() + "\n")
print(f"gtk-theme.py: {theme} and {out} written")
