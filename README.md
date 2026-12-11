# Airly OS

A clean, fast Linux desktop with a glass look, built on Fedora and KDE Plasma.

> **Status: early preview. [Airly OS 0.1](https://github.com/Smaran-Prakash-Jani/airly-os/releases/tag/v0.1.0) is out.**
> It isn't ready for daily use yet: try it in a virtual machine or from a USB stick first.
> Website: [airly-os-website.vercel.app](https://airly-os-website.vercel.app)

## Editions

Four editions of one system. Every edition is the same Airly desktop underneath, so you can switch
between them later without reinstalling (`bootc switch`), and keep your files.

| Edition | For | Status |
|---|---|---|
| **Airly OS** | Everyday use: a calm, fast desktop that works with your Android phone | Available, 0.1 |
| **KosmiK Airly OS** | Security work, penetration testing and bug bounties: 70 tools built in, our own Security app and Scope Lock | In development |
| **Albye Airly OS** | A voice assistant built in: wake it with "Hey Albye", "Hey Airly" or a name you choose; local models by default, or Claude, ChatGPT or Gemini with a key or your account | In development |
| **Airly OS Ultra** | Everything: Albye's assistant, KosmiK's tools and the AI coding tools (Claude Code, Codex, Antigravity, Freebuff, Gemini CLI, Qwen Code) | In development |

### What your computer needs

Minimum, then recommended. All editions need a 64-bit Intel or AMD PC with UEFI firmware (not
Apple Silicon or other ARM computers yet). The figures for KosmiK, Albye and Ultra are targets
while they are in development.

| | Airly OS | KosmiK Airly OS | Albye Airly OS | Airly OS Ultra |
|---|---|---|---|---|
| Processor | 2 cores / 4 cores | 4 cores / 8 cores | 4 cores / 8 cores | 6 cores / 8 or more |
| Memory | 4 GB / 8 GB | 8 GB / 16 GB | 8 GB / 16 GB | 16 GB / 32 GB |
| Storage | 40 GB / 64 GB SSD | 64 GB / 256 GB SSD | 64 GB / 128 GB SSD | 128 GB SSD / 512 GB NVMe SSD |
| Graphics | Intel HD 500, AMD Radeon from 2014, NVIDIA GTX 16 or newer / Intel Iris Xe, AMD Radeon 680M or NVIDIA RTX | Same as Airly OS / NVIDIA RTX or AMD Radeon RX for password cracking | Same as Airly OS (the assistant can run on the processor) / NVIDIA RTX or AMD Radeon with 8 GB video memory | NVIDIA RTX or AMD Radeon with 6 GB video memory / NVIDIA RTX with 12 GB or more |
| Also | 8 GB USB stick to install / an Android phone for the phone features | 8 GB USB stick / a USB Wi-Fi adapter with monitor mode | Microphone and speakers / a headset; internet for cloud models | Microphone and speakers / monitor-mode Wi-Fi adapter and a headset |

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
- Four 5K wallpapers (Tide, Bloom, Grove, Aurora), each in light and dark.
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

### Coming in v0.1

- **Airly Glass:** one built-in glass effect (blur, edge refraction and a lit rim in a
  single pass) for the menu bar, dock, menus and notifications, with one setting:
  Off, Subtle or Full.
- **Airly AI:** an assistant that runs on your device by default.
- **Control Centre**, an **Appearance** page in Settings, and smoother motion.

## Images

| Image | For |
|---|---|
| `ghcr.io/smaran-prakash-jani/airly-os` | AMD and Intel graphics |
| `ghcr.io/smaran-prakash-jani/airly-os-nvidia` | NVIDIA graphics (open driver) |

### Try it

Download the ISO from the [latest release](https://github.com/Smaran-Prakash-Jani/airly-os/releases/latest).
It is about 6 GB, so it comes in three parts; the release page shows the one command that joins
them on Windows, macOS and Linux. Write the ISO to a USB stick (for example with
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
