#!/usr/bin/python3
"""Turns MacTahoe (GPL-3.0) into the Airly and Airly Dark icon themes, at image build time.

MacTahoe gives Airly OS the Mac's look: rounded app icons, blue folders, System Settings-style
icons. Some of its icons copy Apple's own apps (Finder, Safari, Calculator, Terminal...), show
Apple hardware or the Apple logo, or carry Intel's logo. Those are taken out, along with every
icon that links to them, and the Airly tile of the same name goes in their place: our
hand-made core icons, or else the Papirus icon on an Airly tile (Airly-Tiles, made by
icons.py). Taking an icon out is not enough on its own: KDE tries shorter forms of a name
("preferences-desktop-display", "preferences-desktop"...) inside a theme before the themes it
inherits from, so a shorter MacTahoe icon could stand in for it.

App folders come first in the theme's folder list: KDE uses the first folder that has a name, and
some names are both an app and a toolbar symbol in MacTahoe.

MacTahoe also draws the Apple logo as KDE's "start here" icon (the Application Launcher, the
Welcome Center's tour) in every size. Those go from every folder, and Airly's logo takes their
place.

The hand-made core icons also come in a dark look (core_icons.py), for Airly Dark. Its app folder
is Airly's own (a link), so they go in a folder of its own, listed first.

    mac-icons.py <Airly> <Airly-Dark> <Airly-Tiles> <Papirus> <hand-made icon folder> <hicolor> \
        <hand-made dark icon folder>
"""
import configparser
import os
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from icons import visible_app_icons  # noqa: E402

# Copies of Apple's apps and System Settings panes, or icons with the Apple logo.
APPLE = """
accessories-dictionary accessories-podcast accessories-screenshot accessories-system-cleaner
accessories-text-editor addressbook application-default-icon applications-system basket calc
calendar cheese chess com.github.johnfactotum.QuickLookup credentials-preferences deja-dup desktop
dock dev.Cogitri.Health eyedropper file-manager folio fonts gnome-books gnome-disks gnome-maps
gnome-music gnome-sound-recorder gnome-todo gnome-twofactorauth go-for-it google-music icloud
indicator-weather input-mouse internet-mail jockey kwalletmanager libreoffice-calc
libreoffice-impress libreoffice-writer mailspring menu-editor multimedia-volume-control
multitasking-view okular onboard online-accounts online-account org.gnome.Evolution-alarm-notify
org.gnome.Loupe org.gnome.PasswordSafe org.gnome.PowerStats org.gnome.Ptyxis
org.gnome.Terminal.Preferences org.gnome.Totem pcbcalculator pcbcalculator-nightly pika-backup
polari preferences preferences-desktop-activities preferences-desktop-cryptography
preferences-desktop-display-color preferences-desktop-display-nightcolor preferences-desktop-display
preferences-desktop-icons preferences-desktop-keyboard preferences-desktop-locale
preferences-desktop-navigation preferences-desktop-notification preferences-desktop-peripherals
preferences-desktop-plasma preferences-desktop-thunderbolt preferences-desktop-wallpaper
preferences-security preferences-system-backup preferences-system-network-ntp
preferences-system-parental-controls preferences-system-search preferences-system-time
preferences-system safari shotwell slingscold snapdrop software-properties softwarecenter
softwarecenter-debian softwarecenter-ubuntu sticky system-software-install system-software-update
tapple terminal tomboy touchpad-indicator utilities-system-monitor utilities-terminal variety
variety-slideshow vidcutter view-app-grid web-browser web-google-maps xwaylandvideobridge
org.kde.gwenview gwenview org.kde.kcalc kcalc accessories-calculator org.kde.okular kmenuedit
org.kde.konsole konsole systemsettings partitionmanager kwalletmanager5 org.kde.kwalletmanager5
""".split()
# Apple hardware: iMac, MacBook, iPhone, iPad, iPod, Magic Mouse and Trackpad, the Command key.
HARDWARE = """
computer computer-laptop drive-harddisk-root phone-apple-iphone phone tablet multimedia-player
video-television input-touchpad
""".split()
# Intel's logo.
INTEL = "com.leinardi.gst hwinfo indicator-cpufreq preferences-devices-cpu cpu memory".split()
# The Apple logo itself: KDE's "start here" menu icons and the folder icon for "apple", in the
# places, status and mimes folders at every size.
START_HERE = "start-here start-here-kde start-here-kde-plasma".split()
APPLE_LOGO = {*START_HERE, *(f"{name}-symbolic" for name in START_HERE), "folder-apple", "folder-apple-symbolic"}

EXTENSIONS = (".svg", ".svgz", ".png")


def stem(path: Path) -> str:
    name = path.name
    for ext in EXTENSIONS:
        if name.endswith(ext):
            return name[: -len(ext)]
    return name


def read_index(theme: Path) -> configparser.ConfigParser:
    index = configparser.ConfigParser(interpolation=None, strict=False)
    index.optionxform = str
    index.read(theme / "index.theme")
    return index


def folders(index: configparser.ConfigParser) -> list[str]:
    return [f for f in index["Icon Theme"].get("Directories", "").split(",") if f]


def replaceable(folder: str) -> bool:
    """Folders whose icons are pictures (not one-colour symbols): app icons, the System Settings
    icons and every scalable folder."""
    parts = folder.split("/")
    return (parts[0] == "apps" and parts[1] != "symbolic") or parts[0] == "preferences" or parts[1] == "scalable"


def own_folder(theme: Path, folder: str) -> bool:
    """False for folders the theme links in from another theme (MacTahoe-dark shares the scalable
    folders of MacTahoe), which are handled there."""
    path = theme
    for part in folder.split("/"):
        path = path / part
        if path.is_symlink():
            return False
    return path.is_dir()


def chain(icon: Path) -> set[str]:
    """The names along a chain of links, from the icon to the drawing."""
    names, path = {stem(icon)}, icon
    while path.is_symlink() and len(names) < 32:
        path = path.parent / os.readlink(path)
        names.add(stem(path))
    return names


def denied_icons(theme: Path, deny: set[str]) -> list[tuple[Path, str]]:
    """The denied icons and every icon linking to one through any chain of links, as (file,
    context). Everything is found before anything is removed, so no link is left dangling."""
    found = []
    for folder in folders(read_index(theme)):
        if not replaceable(folder) or not own_folder(theme, folder):
            continue
        for icon in sorted((theme / folder).iterdir()):
            if chain(icon) & deny:
                found.append((icon, folder.split("/")[0]))
    return found


def apple_logos(theme: Path) -> list[Path]:
    """The APPLE_LOGO icons and every icon linking to one (Xfce's menu icon does), in all of the
    theme's own folders but the app folders: there, start-here-kde-plasma is Plasma's logo."""
    found = []
    for folder in folders(read_index(theme)):
        if folder.split("/")[0] in ("apps", "apps@2x") or not own_folder(theme, folder):
            continue
        found += [icon for icon in sorted((theme / folder).iterdir()) if chain(icon) & APPLE_LOGO]
    return found


def put_logo(theme: Path, hicolor: Path, text: str) -> int:
    """Airly's logo as the start-here icons: the colour logo in places/scalable, the
    one-colour one in places/symbolic, in the text colour of the theme's other symbols (KDE
    recolours it to the look in use; GTK apps keep this colour)."""
    put = 0
    for folder, suffix in (("places/scalable", ""), ("places/symbolic", "-symbolic")):
        if not own_folder(theme, folder):
            continue
        if suffix:
            drawing = (hicolor / "symbolic/apps/airly-os-symbolic.svg").read_text()
            assert "#232629" in drawing, "airly-os-symbolic.svg: text colour not found"
            drawing = drawing.replace("#232629", text)
        else:
            drawing = (hicolor / "scalable/apps/airly-os.svg").read_text()
        first = theme / folder / f"{START_HERE[0]}{suffix}.svg"
        first.write_text(drawing)
        for name in START_HERE[1:]:
            os.symlink(first.name, theme / folder / f"{name}{suffix}.svg")
        put += len(START_HERE)
    return put


def replacement(name: str, tiles: Path, papirus: Path) -> Path | None:
    for ext in (".svgz", ".svg"):
        tile = tiles / "scalable" / "apps" / f"{name}{ext}"
        if tile.exists():
            return Path(os.path.realpath(tile))
    for size in ("64x64", "48x48"):
        found = sorted((papirus / size).glob(f"*/{name}.svg"))
        if found:
            return Path(os.path.realpath(found[0]))
    return None


def apps_folder(theme: Path) -> Path:
    return theme / "apps" / "scalable"


def write_index(theme: Path, name: str, comment: str, inherits: str, first: str | None = None) -> None:
    index = read_index(theme)
    head = index["Icon Theme"]
    head["Name"], head["Comment"], head["Inherits"] = name, comment, inherits
    # MacTahoe limits KDE to .svg files; the Airly tiles put in above are .svgz.
    head.pop("KDE-Extensions", None)
    for key in ("Directories", "ScaledDirectories"):
        listed = [f for f in head.get(key, "").split(",") if f and f != first]
        apps = [f for f in listed if f.split("/")[0] in ("apps", "apps@2x")]
        head[key] = ",".join(([first] if first and key == "Directories" else []) + apps
                             + [f for f in listed if f not in apps])
    if first:
        index[first] = {"Size": "64", "Context": "Applications", "MinSize": "16", "MaxSize": "512",
                        "Type": "Scalable"}
    lines = []
    for section in index.sections():
        lines.append(f"[{section}]")
        lines += [f"{k}={v}" for k, v in index[section].items()]
        lines.append("")
    (theme / "index.theme").write_text("\n".join(lines))


def main(light: Path, dark: Path, tiles: Path, papirus: Path, handmade: Path, hicolor: Path,
         handmade_dark: Path) -> None:
    own = {stem(icon) for icon in handmade.iterdir()}
    deny = set(APPLE) | set(HARDWARE) | set(INTEL) | own
    plan = {theme: denied_icons(theme, deny) for theme in (light, dark)}
    for icons in plan.values():
        for icon, _ in icons:
            icon.unlink()
    logos = [icon for theme in (light, dark) for icon in apple_logos(theme)]
    for icon in logos:
        icon.unlink()
    # MacTahoe's own text colours for symbols: dark grey, and light grey in the dark theme.
    put = put_logo(light, hicolor, "#363636") + put_logo(dark, hicolor, "#dedede")
    removed = {stem(icon): context for icon, context in plan[light]}
    removed_dark = {stem(icon): context for icon, context in plan[dark]}
    replaced = 0
    for name in sorted(set(removed) | set(removed_dark)):
        source = replacement(name, tiles, papirus)
        if source is None:
            continue
        # Tiles are app icons; a Papirus device or place icon goes back to its own context.
        # The dark theme links to these scalable folders, so one copy serves both.
        context = removed.get(name) or removed_dark[name]
        folder = light / context / "scalable"
        if source.is_relative_to(Path(os.path.realpath(tiles))) or not own_folder(light, f"{context}/scalable"):
            folder = apps_folder(light)
        shutil.copyfile(source, folder / f"{name}{''.join(source.suffixes[-1:])}")
        replaced += 1
    # The hand-made core icons always win, in the dark look in their dark version.
    for icon in sorted(handmade.iterdir()):
        shutil.copyfile(icon, apps_folder(light) / icon.name)
    core_dark = dark / "apps" / "core"
    core_dark.mkdir(exist_ok=True)
    for icon in sorted(handmade_dark.iterdir()):
        shutil.copyfile(icon, core_dark / icon.name)
    # Apps MacTahoe draws only as a small symbol (KFind's magnifier) or not at all: the tile goes
    # into Airly itself, or the symbol would stand in for the app at every size.
    apps = apps_folder(light)
    on_tiles = []  # apps shown with a Papirus drawing on a tile: candidates for a hand-made icon
    for name in sorted(visible_app_icons()):
        if any((apps / f"{name}{ext}").exists() for ext in EXTENSIONS):
            if name in removed and name not in own:
                on_tiles.append(name)
            continue
        source = replacement(name, tiles, papirus)
        if source is not None and source.is_relative_to(Path(os.path.realpath(tiles))):
            shutil.copyfile(source, apps / f"{name}{''.join(source.suffixes[-1:])}")
            replaced += 1
            on_tiles.append(name)
    print("Airly icons: apps on a Papirus tile (no MacTahoe or hand-made icon):", " ".join(on_tiles) or "none")
    write_index(light, "Airly", "Airly OS icons, based on MacTahoe by Vince Liuice",
                "Airly-Tiles,breeze,hicolor")
    write_index(dark, "Airly Dark", "Airly OS icons for the dark look, based on MacTahoe by Vince Liuice",
                "Airly-Tiles-Dark,breeze,hicolor", first="apps/core")
    print(f"Airly icons: {len(removed)} + {len(removed_dark)} (dark) MacTahoe icons taken out, "
          f"{replaced} Airly icons put in their place; {len(logos)} Apple logos taken out, "
          f"{put} Airly logos put in")


if __name__ == "__main__":
    main(*(Path(arg) for arg in sys.argv[1:8]))
