# Vanguard OS

A clean, fast Linux desktop with a glass look, built on Fedora and KDE Plasma.

> **Status: early development (v0.1 in progress).** It builds and boots, but it is not ready
> for daily use yet. Try it in a virtual machine or from a USB stick.

## What it is

Vanguard OS is a Linux distribution. The whole system ships as one signed image, rebuilt
every day from Fedora and [Universal Blue](https://universal-blue.org):

- **Clean:** few preinstalled apps, no usage counting, and file indexing by name only.
- **Safe updates:** updates download in the background and switch over on the next restart.
  The previous version stays in the boot menu, so a bad update is one restart away from undone.
- **Signed:** every image is signed. Installed systems accept updates only when they carry
  the Vanguard OS signature.
- **NVIDIA ready:** a separate image ships NVIDIA's open driver, already built and tested
  (RTX 20-series, GTX 16-series and newer).
- **Apps:** thousands of sandboxed apps from [Flathub](https://flathub.org), through Discover.

### The desktop

- A menu bar along the top, with the active app's menus (KDE and Qt apps), status and the clock.
- A floating dock that moves out of the way of windows.
- Inter for the interface and JetBrains Mono for code.
- Vanguard Dark and Vanguard Light colour schemes, with one accent: gel blue, the colour of
  the rim light in the Studio wallpaper.

### Coming in v0.1

- **Vanguard Glass:** one built-in glass effect (blur, edge refraction and a lit rim in a
  single pass) for the menu bar, dock, menus and notifications, with one setting:
  Off, Subtle or Full.
- **Airly AI:** an assistant that runs on your device by default.
- **Control Centre**, an **Appearance** page in Settings, and smoother motion.

## Images

| Image | For |
|---|---|
| `ghcr.io/smaran-prakash-jani/vanguard-os` | AMD and Intel graphics |
| `ghcr.io/smaran-prakash-jani/vanguard-os-nvidia` | NVIDIA graphics (open driver) |

### Try it

ISOs are built on demand by the **Build ISO** workflow while v0.1 is in progress. Download one
from the workflow's artifacts, write it to a USB stick (for example with
[Fedora Media Writer](https://flathub.org/apps/org.fedoraproject.MediaWriter) or Etcher), and
boot from it. The live session can install Vanguard OS.

### Switch an existing Fedora Atomic or Universal Blue system

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/smaran-prakash-jani/vanguard-os:latest
# NVIDIA: ghcr.io/smaran-prakash-jani/vanguard-os-nvidia:latest
```

The first switch can't check the signature yet, because the Vanguard OS key arrives with the
image; leave out `--enforce-container-sigpolicy` the first time if it refuses. With Secure Boot
on, NVIDIA users run `ujust enroll-secure-boot-key` once and enter `universalblue` on the
blue screen after the restart.

### Verify an image

```bash
cosign verify --key cosign.pub ghcr.io/smaran-prakash-jani/vanguard-os:latest
```

## How it's built

```
Containerfile               Fedora 45 KDE (ublue kinoite-main) + our files and settings
build_files/build.sh        packages, branding, signature policy, services, NVIDIA, boot splash
system_files/               files copied into the image: Plasma look and layout, colours, fonts, wallpapers
components/glass/           Vanguard Glass, the glass effect (a KWin effect in C++ and GLSL)
branding/                   sources for the wallpapers, logo and colour schemes, and the scripts that render them
iso/                        the live session and installer used only to build the ISO
.github/workflows/          build.yml (signed images, daily), build-iso.yml (ISO on demand)
```

To change the wallpapers or logo, edit `branding/src/*.svg` and run
`npm i --no-save --prefix branding sharp && node branding/render.cjs`.
To change the colours, edit `branding/colors.py` and run `python3 branding/colors.py`.

## Credits and licences

- Code: [GPL-3.0-or-later](LICENSE).
- Artwork (wallpapers, logo): [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- Vanguard Glass is based on KWin's Blur effect (GPL-2.0-or-later). The Vanguard Plasma style is
  Breeze's translucent backgrounds made more see-through, by the KDE Visual Design Group
  (LGPL-2.0-or-later).
- Built on [Fedora](https://fedoraproject.org), [KDE Plasma](https://kde.org/plasma-desktop/)
  and [Universal Blue](https://universal-blue.org). The build setup started from
  [ublue-os/image-template](https://github.com/ublue-os/image-template) and the live ISO from
  [Titanoboa](https://github.com/ublue-os/titanoboa)'s example, both Apache-2.0
  ([licence](LICENSES/Apache-2.0.txt)).
- Vanguard OS is not affiliated with Fedora, KDE, Universal Blue or Apple.
