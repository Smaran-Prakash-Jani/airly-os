# Airly OS

A clean, fast Linux desktop with a glass look, built on Fedora and KDE Plasma.

> **Status: early preview. [Airly OS 0.2](https://github.com/Smaran-Prakash-Jani/airly-os/releases/tag/v0.2.0) is out.**
> It isn't ready for daily use yet: try it in a virtual machine or from a USB stick first.
> Website: [airly-os-website.vercel.app](https://airly-os-website.vercel.app)

## What it is

Airly OS is a Linux distribution. The whole system ships as one signed image, rebuilt
every day from Fedora and [Universal Blue](https://universal-blue.org):

- **Clean:** few preinstalled apps, no usage counting, and file indexing by name only.
- **Safe updates:** updates download in the background and switch over on the next restart.
  The previous version stays in the boot menu, so a bad update is one restart away from undone.
- **Signed:** every image is signed. Installed systems accept updates only when they carry
  the Airly OS signature.
- **NVIDIA ready:** a separate image ships NVIDIA's open driver, already built and tested
  (RTX 20-series, GTX 16-series and newer).
- **Apps:** thousands of sandboxed apps from [Flathub](https://flathub.org), through Discover.

### The desktop

- **Menu bar** along the top: the Airly menu (About, Settings, App Store, Force Quit,
  Sleep, Restart, Shut Down, Lock, Log Out), the front app's name and its menus (KDE and Qt
  apps), status, search, Control Centre and the clock.
- **Search,** like Spotlight: the magnifier in the menu bar, or tap Meta. Apps, files, settings,
  sums and more, in a glass panel in the middle of the screen.
- **Control Centre** in the menu bar: Wi-Fi, Bluetooth, Focus (do not disturb), Dark Mode,
  display brightness, sound and what is playing, in one panel. Volume, brightness and other
  changes show in a small glass panel under the menu bar, at the right.
  Edit Controls: drag a control's corner to resize it (a button to a pill, Now Playing from a
  square to a strip); the glass stretches and its neighbours spring out of the way.
- **The notch,** a black tab at the top centre: point at it for what's playing and this week's
  dates; drop files on it to keep them on its shelf or send them to your phone (KDE Connect).
  Off in Settings > Appearance.
- **Dock**, Airly's own: glass, magnification, a dot under open apps, Keep in Dock, the
  trash, and **Launchpad** with every app and search.
- **Window frames** with close, minimise and maximise as traffic lights on the left, a centred
  title (the document, not the app, which the menu bar shows), rounded corners and soft shadows.
  New windows open in the middle of the screen; more windows of the same app are cascaded.
  Windows wobble a little while dragged and turn see-through while moving; with Liquid Clear
  they stay glass in full screen too (browsers excepted).
- **Lock screen** like the Mac's: the date and a large clock in Liquid Glass digits on a sharp
  wallpaper, what's playing under it, and your picture and name at the bottom, with a glass
  password field that shakes at a wrong password.
- **Files** looks like the Finder: one-colour sidebar icons, capsule selections with a bright
  rim, capsule toolbar buttons, item counts under folders and Downloads in date groups.
- **Icons:** every app on the same rounded tile, with hand-made icons for the core apps, which
  have plain names: Files, Terminal and App Store (searching for Dolphin, Konsole or Discover
  still finds them).
- Nine 5K wallpapers (Tide, Bloom, Grove, Aurora, Hills, Dune, Ribbon, Lagoon, Peaks), each in
  light and dark, and **Airly Live**: six of them moving, as seamless loops.
- Inter for the interface and JetBrains Mono for code.
- Airly Light (the default) and Airly Dark colour schemes, with one blue accent.
- **Mac keys,** with Meta as Command: tap Meta to search, Meta+Tab to switch apps (one large icon
  per app), Meta+` for the windows of one app, Meta+Shift+3 / 4 / 5 for screenshots.
- Minimising pours the window into its dock icon; menus are frosted glass; the Terminal follows
  the light or dark look; touchpads scroll the natural way, like a Mac.

### AI tools, ready at first login

Claude Code, Codex, Gemini CLI, Qwen Code, Freebuff, OpenCode, Kimi Code and the Antigravity
CLI are installed for each user at first login, straight from their makers, into `~/.local`.
They update themselves and need no administrator password. `ai-tools-setup --list` shows
what is installed; Node.js and npm come with the system (`npm install -g` installs into your
home folder).

### New in 0.2

- **Notification Centre:** click the date and time for every notification, with widgets
  below (calendar, weather, now playing, tasks, battery, system); Edit Widgets to choose them.
  Glass banners at the top right, grouped by app, with inline reply.
- **Control Centre:** 19 more controls (Airplane Mode, Hotspot, VPN, Keyboard Brightness,
  Low Power, Keep Awake, Screen Saver, Colour Picker, Zoom and more), dragged into place
  from a gallery.
- **The notch:** volume, brightness and other changes show in it; a handwritten hello at login,
  your tasks, the lyrics of what's playing, and a little dot-matrix character.
- **Dock:** Genie or Scale minimising, bounce on launch, glass styles (Liquid, Frosted, Tinted,
  Clear), open apps only, dimmed hidden apps, and the Launchpad and Downloads items optional.
- **Icons:** hand-made glass icons for more apps, and three looks: Default, Tinted (in your
  accent colour) and Clear (see-through greyscale).
- **Camera:** an own camera app with 25 effects (Polaroid, Warm, Comic, Thermal and more),
  photo, 4-Up and video, a timer and a flash.
- **Lock screen:** moving wallpaper, and the glass clock refined: the wallpaper shows through the
  digits a little magnified, with lit edges, and the time rises into place.
- **Screen saver:** ASCII scenes, shuffled, with what's playing.
- **Apps:** Spotify (styled like Airly, with the Spicetify Marketplace), Apple Music (Cider),
  Zen Browser, Proton VPN, OBS Studio, Etcher, Orbit and Orbit Relay. Spotify and Apple Music
  arrive by themselves from Flathub once a new computer is online; the rest is there at first start.
- **Benchmark:** an own app that measures the desktop and stress-tests the processor and graphics.
- **Lighter:** a desktop at rest redraws the screen far less, and the screen saver gives its
  memory back.
- **Software Update** in Settings and the Airly menu; full screen like a Mac, in its own Space;
  GTK apps and Firefox in the Airly look; a see-through Terminal; plain app names.

### Coming next

- **Airly AI:** an assistant that runs on your device by default.
- **Airly Link** for your phone, and face unlock.

## Images

| Image | For |
|---|---|
| `ghcr.io/smaran-prakash-jani/airly-os` | AMD and Intel graphics |
| `ghcr.io/smaran-prakash-jani/airly-os-nvidia` | NVIDIA graphics (open driver) |

### Try it

Download the ISO from the [Internet Archive](https://archive.org/details/airly-os-0.2):
`airly-os` for AMD and Intel graphics, `airly-os-nvidia` for NVIDIA graphics. Each is one file
(about 8 GB), with its checksum beside it. Write the ISO to a USB stick of 16 GB or more (for example with
[Fedora Media Writer](https://flathub.org/apps/org.fedoraproject.MediaWriter) or Etcher) and
boot from it. The live session can install Airly OS.

### Switch an existing Fedora Atomic or Universal Blue system

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/smaran-prakash-jani/airly-os:latest
# NVIDIA: ghcr.io/smaran-prakash-jani/airly-os-nvidia:latest
```

The first switch can't check the signature yet, because the Airly OS key arrives with the
image; leave out `--enforce-container-sigpolicy` the first time if it refuses. With Secure Boot
on, NVIDIA users run `ujust enroll-secure-boot-key` once and enter `universalblue` on the
blue screen after the restart.

### Verify an image

```bash
cosign verify --key cosign.pub ghcr.io/smaran-prakash-jani/airly-os:latest
```

## How it's built

```
Containerfile               Fedora 45 KDE (ublue kinoite-main) + our files and settings
build_files/build.sh        packages, branding, signature policy, services, NVIDIA, boot splash
system_files/               files copied into the image: Plasma look and layout, colours, fonts, wallpapers
components/glass/           Airly Glass, the glass effect (a KWin effect in C++ and GLSL)
components/corners/         rounded screen corners, like a MacBook's display (a KWin effect)
components/decoration/      window frames with traffic-light buttons (a KWin decoration in C++)
components/dock/            the dock and Launchpad (C++ and QML)
components/menubar/         the Airly menu and front app name in the menu bar (QML)
components/controlcentre/   Control Centre (QML)
components/search/          the search button in the menu bar, which also takes the Meta key (QML)
components/runner/          the running cat in the menu bar, with processor, memory and storage use (QML)
components/osd/             the volume, brightness and other on-screen displays (QML)
components/appearance/      the Appearance page in System Settings
build_files/mac-icons.py    builds the Airly icon themes from MacTahoe, minus Apple look-alikes
build_files/icons.py        builds Airly Tiles: Papirus app icons on Airly tiles, the fallback
build_files/kvantum.py      builds the Airly Kvantum styles (Mac-style controls) from MacTahoe
branding/                   sources for the wallpapers, logo, icons and colour schemes, and their scripts
iso/                        the live session and installer used only to build the ISO
.github/workflows/          build.yml (signed images, daily), build-iso.yml (ISO on demand)
```

To change the logo, edit `branding/src/*.svg` and run
`npm i --no-save --prefix branding sharp && node branding/render.cjs`. Wallpapers come from
`python3 branding/wallpapers.py`, the Plasma style from `python3 branding/plasma_style.py` and
the core icons from `python3 branding/core_icons.py` and the System Settings icons from
`python3 branding/settings_icons.py`.
To change the colours, edit `branding/colors.py` and run `python3 branding/colors.py`.

## Credits and licences

- Code: [GPL-3.0-or-later](LICENSE).
- Artwork (wallpapers, logo, core icons): [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- Airly Glass is based on KWin's Blur effect (GPL-2.0-or-later).
- Icons: [MacTahoe](https://github.com/vinceliuice/MacTahoe-icon-theme) by Vince Liuice (GPL-3.0),
  without the icons that copy Apple's apps, hardware or logo. Those, and apps MacTahoe has no icon
  for, get [Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme) icons (GPL-3.0)
  placed on Airly tiles.
- Controls: the [MacTahoe KDE](https://github.com/vinceliuice/MacTahoe-kde) Kvantum theme by Vince
  Liuice (LGPL-3.0) in Airly's colours, drawn by [Kvantum](https://github.com/tsujan/Kvantum).
- Built on [Fedora](https://fedoraproject.org), [KDE Plasma](https://kde.org/plasma-desktop/)
  and [Universal Blue](https://universal-blue.org). The build setup started from
  [ublue-os/image-template](https://github.com/ublue-os/image-template) and the live ISO from
  [Titanoboa](https://github.com/ublue-os/titanoboa)'s example, both Apache-2.0
  ([licence](LICENSES/Apache-2.0.txt)).
- Airly OS is not affiliated with Fedora, KDE, Universal Blue or Apple, nor with Airly, the air
  quality company.
