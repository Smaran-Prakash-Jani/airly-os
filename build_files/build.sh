#!/usr/bin/bash
# Builds Airly OS on top of Universal Blue's kinoite-main image (Fedora + KDE Plasma).
# Runs inside the container build; see the Containerfile.
set -xeuo pipefail

: "${VARIANT:=main}"                 # main | nvidia
: "${IMAGE_NAME:=airly-os}"
: "${IMAGE_VENDOR:=smaran-prakash-jani}"
: "${IMAGE_TAG:=latest}"
AIRLY_VERSION="0.2"
FEDORA_VERSION="$(rpm -E %fedora)"
IMAGE_REF="ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}"
REPO_URL="https://github.com/Smaran-Prakash-Jani/airly-os"

### Files ######################################################################
cp -a /ctx/system_files/. /
# The light look shares the dark look's desktop layout and start-up screen. Plasma refuses a
# package file reached through a link that leaves the package, so they are copied, not linked.
for part in layouts splash; do
    cp -a "/usr/share/plasma/look-and-feel/org.airlyos.desktop/contents/${part}" \
        /usr/share/plasma/look-and-feel/org.airlyos.desktop.light/contents/
done
# Airly's own compiled parts (see the components stage in the Containerfile).
cp -a /ctx/components/. /
# The on-screen display (components/osd) replaces Osd.qml and OsdItem.qml in Plasma's module,
# which otherwise loads its own compiled copy ("prefer" in qmldir). If Plasma renames or moves
# them, stop here rather than ship a display that fails to load.
osd=/usr/lib64/qt6/qml/org/kde/plasma/workspace/osd
grep -qx 'Osd [0-9.]* Osd.qml' "${osd}/qmldir"
grep -qx 'OsdItem [0-9.]* OsdItem.qml' "${osd}/qmldir"
for file in Osd.qml OsdItem.qml; do
    grep -q 'SPDX-FileCopyrightText: 2026 Airly OS' "${osd}/${file}"
done
sed -i '/^prefer /d' "${osd}/qmldir"

### Packages ###################################################################
# Fedora's updates first (not the kernel: the NVIDIA modules are built for the base image's).
# components/install-build-deps.sh does the same, so Airly's parts are compiled against the KDE
# and Qt builds installed here, even on a day when Fedora has moved past the base image.
dnf5 -y upgrade --exclude='kernel*,kmod-*,akmod*'
dnf5 -y install \
    rsms-inter-fonts \
    jetbrains-mono-fonts-all \
    papirus-icon-theme \
    kvantum \
    adw-gtk3-theme \
    nodejs \
    nodejs-npm \
    plasma-welcome \
    kde-connect \
    kcalc \
    kclock \
    lm_sensors \
    qt6-qtmultimedia \
    plymouth-plugin-two-step \
    plymouth-theme-spinner

# KDE's first-start wizard ("Welcome to Plasma Desktop"): the installer has already made the
# account, so an installed Airly OS starts at its login screen.
if rpm -q plasma-setup >/dev/null; then
    dnf5 -y remove --no-autoremove plasma-setup
fi

### Apps from their makers ######################################################
# Downloaded while building and checked against these checksums: a file that changes stops the build.
fetch() {
    curl --retry 3 -fLo "$3" "$1"
    echo "$2  $3" | sha256sum -c -
}
# balenaEtcher, to write a downloaded system onto a USB stick or memory card (Apache-2.0; its own
# RPM, which keeps to /usr).
fetch https://github.com/balena-io/etcher/releases/download/v2.1.12/balena-etcher-2.1.12-1.x86_64.rpm \
    4a842aee3d1130a85da4c893d2e298c5e00ab10b4b078222965e7a0dccdcabd0 /tmp/balena-etcher.rpm
dnf5 -y install /tmp/balena-etcher.rpm
rm -f /tmp/balena-etcher.rpm
# The program is etcher (/usr/bin/balena-etcher points to it); two links in the package point to
# the folder it was built in, so they point to the program instead.
ln -sf etcher /usr/lib/balena-etcher/balena-etcher
ln -sf etcher /usr/lib/balena-etcher/balenaEtcher
test -x /usr/lib/balena-etcher/etcher
test -x /usr/bin/balena-etcher

# Orbit (a control centre for the computer: gauges, processes, storage, health checks) and Orbit
# Relay (finds and safely repairs common desktop problems), by Airly OS's author. Their AppImages
# are unpacked into /usr/lib, so they start without FUSE and update with the system.
orbit_app() { # repo, release, AppImage, checksum, program, icon file inside, app ID
    local repo="$1" tag="$2" file="$3" sum="$4" program="$5" icon="$6" id="$7"
    # Unpacked in /var/tmp: the AppImage runs to unpack itself, and /tmp may forbid running programs.
    local work=/var/tmp/airly-appimage
    rm -rf "${work}" && mkdir -p "${work}"
    fetch "https://github.com/Smaran-Prakash-Jani/${repo}/releases/download/${tag}/${file}" "${sum}" "${work}/${file}"
    chmod +x "${work}/${file}"
    (cd "${work}" && "./${file}" --appimage-extract >/dev/null)
    rm -rf "/usr/lib/${repo}"
    mv "${work}/squashfs-root" "/usr/lib/${repo}"
    rm -rf "${work}" "/usr/lib/${repo}/app-update.yml" "/usr/lib/${repo}/resources/app-update.yml"
    chmod -R u=rwX,go=rX "/usr/lib/${repo}"
    test -x "/usr/lib/${repo}/${program}"
    install -Dm644 "/usr/lib/${repo}/${icon}" \
        "/usr/share/icons/hicolor/$(dirname "${icon#usr/share/icons/hicolor/}")/${id}.png"
    sed -e "s|^Exec=.*|Exec=/usr/lib/${repo}/${program} %U|" -e "s|^Icon=.*|Icon=${id}|" \
        -e '/^X-AppImage-/d' "/usr/lib/${repo}/${id}.desktop" >"/usr/share/applications/${id}.desktop"
    grep -q "^Exec=/usr/lib/${repo}/${program} %U$" "/usr/share/applications/${id}.desktop"
}
orbit_app orbit-desktop v0.1.0 Orbit-0.1.0-linux-x86_64.AppImage \
    0ae5dd8f24d33cc21db13fb1e19fefcb04512508b7b054645f527b6fd3dd2801 orbit \
    usr/share/icons/hicolor/512x512/apps/orbit.png io.github.Smaran_Prakash_Jani.orbit-desktop
orbit_app orbit-relay v0.1.1 Orbit-Relay-0.1.1-linux-x86_64.AppImage \
    561a9ece975ebf4537b30edb6dd9b45298bfadb159da5adf83dd623d7f432022 orbit-relay \
    usr/share/icons/hicolor/256x256/apps/orbit-relay.png io.github.Smaran_Prakash_Jani.orbit-relay

# Spicetify (LGPL-2.1), to style Spotify like Airly (libexec/airly/spotify-style), with the
# Marketplace (MIT) for more themes and extensions, and Listening Stats (MIT).
fetch https://github.com/spicetify/cli/releases/download/v2.46.7/spicetify-2.46.7-linux-amd64.tar.gz \
    be73b8c82c445f0d5425ef6044d5d46330fb7a3413d81031225c71bba55bb3e2 /tmp/spicetify.tar.gz
mkdir -p /usr/lib/spicetify
tar xzf /tmp/spicetify.tar.gz --no-same-owner -C /usr/lib/spicetify
test -x /usr/lib/spicetify/spicetify
ln -sf /usr/lib/spicetify/spicetify /usr/bin/spicetify
fetch https://github.com/spicetify/marketplace/releases/download/v1.0.12/marketplace.zip \
    43c8ccff189636cf2a8e8b5ca77e87487d22599ff8dc53b692170f92cbbb4e16 /tmp/marketplace.zip
fetch https://github.com/Xndr2/listening-stats/releases/download/v3.2/listening-stats.zip \
    52c5579999b676e9e9b0910bed120d325102d1494431766bca0ba0fab390c2be /tmp/listening-stats.zip
mkdir -p /usr/share/airly/spicetify/CustomApps
python3 -m zipfile -e /tmp/marketplace.zip /tmp/marketplace
mv /tmp/marketplace/marketplace-dist /usr/share/airly/spicetify/CustomApps/marketplace
python3 -m zipfile -e /tmp/listening-stats.zip /usr/share/airly/spicetify/CustomApps
test -f /usr/share/airly/spicetify/CustomApps/marketplace/index.js
test -f /usr/share/airly/spicetify/CustomApps/listening-stats/manifest.json
rm -rf /tmp/spicetify.tar.gz /tmp/marketplace.zip /tmp/marketplace /tmp/listening-stats.zip

# The screen saver's ASCII scenes (components/screensaver; listed in
# /usr/share/airly/screensaver/scenes.json, stills alongside). Too big for the source tree, so they
# are files of the repository's "scenes-1" release.
while read -r video sum; do
    fetch "https://github.com/Smaran-Prakash-Jani/airly-os/releases/download/scenes-1/${video}" "${sum}" \
        "/usr/share/airly/screensaver/${video}"
done <<'SCENES'
    altitude.webm f8e64d7337f7cd94dcd73d273907260314257e570d4f848a064592897a6203d0
    butterfly.webm 33c90a525d89ec63e6155621ffda2856dc2eb100c740da44c6ad9fb8f380e7a9
    donut.webm 674c23a10d176c5e983aebdaa46f47e50e785e16ab436d87124ead7d3301556c
    ghost-signal.webm 3e02636bd5be99271d7cb99ea043879f0bec3fce351522d5a2ca4d88f1d977e4
    midnight-radio.webm 323256f75edc65a1403b76f0d6b804445f45bfd2f4daf2ce3d767dfec231fa83
    moonrise-lake.webm 87befd5f030d003588abcc57de264bdd718000ddcbbb6deabd33c9b01545ac96
    rooftop-radio.webm ee4f704b82dd41385ff20ca4a4308b809accfe8026406041265213f6533ff80d
    solar-bloom.webm 50af16d3ba1154184fe1e1d6ac301e4b5226748f5c8a8c23c3e370dbb37badc2
    tide.webm 0feebb3eccbf206da162fb58550f3a99698b9762b1b09561beb9b7927bc898cd
SCENES
chmod 0644 /usr/share/airly/screensaver/*.webm

### Branding ###################################################################
# os-release: keep VERSION_ID (dnf and friends rely on it), change the names.
sed -i \
    -e "s|^NAME=.*|NAME=\"Airly OS\"|" \
    -e "s|^PRETTY_NAME=.*|PRETTY_NAME=\"Airly OS ${AIRLY_VERSION}\"|" \
    -e "s|^VERSION=.*|VERSION=\"${AIRLY_VERSION} (Fedora ${FEDORA_VERSION} base)\"|" \
    -e "s|^ID=.*|ID=airly\nID_LIKE=\"fedora\"|" \
    -e "s|^VARIANT=.*|VARIANT=\"Desktop\"|" \
    -e "s|^VARIANT_ID=.*|VARIANT_ID=${IMAGE_NAME}|" \
    -e "s|^LOGO=.*|LOGO=airly-os|" \
    -e "s|^HOME_URL=.*|HOME_URL=\"${REPO_URL}\"|" \
    -e "s|^DOCUMENTATION_URL=.*|DOCUMENTATION_URL=\"${REPO_URL}#readme\"|" \
    -e "s|^SUPPORT_URL=.*|SUPPORT_URL=\"${REPO_URL}/issues\"|" \
    -e "s|^BUG_REPORT_URL=.*|BUG_REPORT_URL=\"${REPO_URL}/issues\"|" \
    -e "s|^DEFAULT_HOSTNAME=.*|DEFAULT_HOSTNAME=\"airly\"|" \
    -e "/^REDHAT_BUGZILLA_PRODUCT/d" \
    -e "/^REDHAT_SUPPORT_PRODUCT/d" \
    /usr/lib/os-release
grep -q '^LOGO=' /usr/lib/os-release || echo 'LOGO=airly-os' >>/usr/lib/os-release
grep -q '^DEFAULT_HOSTNAME=' /usr/lib/os-release || echo 'DEFAULT_HOSTNAME="airly"' >>/usr/lib/os-release
echo "IMAGE_VERSION=\"${AIRLY_VERSION}\"" >>/usr/lib/os-release
cat /usr/lib/os-release

# Universal Blue's tools read the image identity from here.
if [[ -f /usr/share/ublue-os/image-info.json ]]; then
    tmp="$(mktemp)"
    jq --arg name "${IMAGE_NAME}" --arg vendor "${IMAGE_VENDOR}" --arg ref "ostree-image-signed:docker://${IMAGE_REF}" \
        --arg tag "${IMAGE_TAG}" --arg fedora "${FEDORA_VERSION}" \
        '."image-name"=$name | ."image-vendor"=$vendor | ."image-ref"=$ref | ."image-tag"=$tag
         | ."image-flavor"=(if $name|endswith("-nvidia") then "nvidia" else "main" end)
         | ."base-image-name"="kinoite" | ."fedora-version"=$fedora' \
        /usr/share/ublue-os/image-info.json >"$tmp"
    mv "$tmp" /usr/share/ublue-os/image-info.json
    chmod 0644 /usr/share/ublue-os/image-info.json
fi

# Fedora's own KDE defaults must not override ours.
for f in /usr/share/kde-settings/kde-profile/default/xdg/kdeglobals; do
    [[ -f "$f" ]] && sed -i 's|^LookAndFeelPackage=.*|LookAndFeelPackage=org.airlyos.desktop.light|' "$f"
done

# Only Airly's own looks in the theme pickers (Quick Settings, Global Theme): Breeze, Breeze Dark,
# Breeze Twilight and Fedora's are taken off the list. Plasma lists the packages whose metadata
# says KPackageStructure "Plasma/LookAndFeel" and has no "hidden" flag, so theirs say another
# structure. They must keep a metadata.json: Plasma loads org.kde.breeze.desktop by name as the
# fallback for every look, and without one it retries forever and the session crashes at start.
# (Plasma 6.8's packages only hold a desktop layout, previews and the start-up screen, which
# Airly's packages have themselves.)
# Airly's packages have no previews yet and showed Breeze's through Plasma's fallback to it:
# copied in first, so they keep a picture once Breeze is off the list.
lnfs=/usr/share/plasma/look-and-feel
for pair in "org.airlyos.desktop.light:org.kde.breeze.desktop" "org.airlyos.desktop:org.kde.breezedark.desktop"; do
    airly="${pair%%:*}" breeze="${pair#*:}"
    if [[ ! -d "${lnfs}/${airly}/contents/previews" && -d "${lnfs}/${breeze}/contents/previews" ]]; then
        cp -a "${lnfs}/${breeze}/contents/previews" "${lnfs}/${airly}/contents/"
    fi
done
for lnf in /usr/share/plasma/look-and-feel/*/; do
    case "$(basename "$lnf")" in
        org.airlyos.*) ;;
        *) [[ -f "${lnf}metadata.json" ]] && python3 - "${lnf}metadata.json" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
data["KPackageStructure"] = "Airly/UnlistedLookAndFeel"
with open(path, "w") as f:
    json.dump(data, f, indent=4)
PY
            ;;
    esac
done
test -f /usr/share/plasma/look-and-feel/org.kde.breeze.desktop/metadata.json
# Plasma loads the looks as the session will, and lists only Airly's.
looks=$(QT_QPA_PLATFORM=offscreen plasma-apply-lookandfeel --list | sort | tr '\n' ' ')
[[ "${looks}" == "org.airlyos.desktop org.airlyos.desktop.light " ]] || { echo "looks: ${looks}" >&2; exit 1; }

# Boot splash: Fedora's spinner, with the Airly mark.
theme=/usr/share/plymouth/themes/airly
cp -an /usr/share/plymouth/themes/spinner/. "$theme"/
rm -f "$theme/spinner.plymouth"
sed -e 's|^Name=.*|Name=Airly OS|' \
    -e 's|^Description=.*|Description=Airly OS boot splash|' \
    -e 's|/spinner$|/airly|' \
    -e 's|^WatermarkVerticalAlignment=.*|WatermarkVerticalAlignment=.42|' \
    /usr/share/plymouth/themes/spinner/spinner.plymouth >"$theme/airly.plymouth"
grep -q '^WatermarkVerticalAlignment=' "$theme/airly.plymouth" ||
    sed -i '/^\[two-step\]/a WatermarkHorizontalAlignment=.5\nWatermarkVerticalAlignment=.42' "$theme/airly.plymouth"
cat "$theme/airly.plymouth"
plymouth-set-default-theme airly

# Icons and app style from MacTahoe by Vince Liuice: icons GPL-3.0, Kvantum style LGPL-3.0.
# Fetched at fixed commits and checked, so every build gets the same files.
mactahoe=/tmp/mactahoe
fetch_mactahoe() { # <repository> <commit> <sha256> <folder>
    mkdir -p "$4"
    curl -fsSL --retry 3 -o "$4.tar.gz" "https://github.com/vinceliuice/$1/archive/$2.tar.gz"
    echo "$3  $4.tar.gz" | sha256sum -c -
    tar xzf "$4.tar.gz" -C "$4" --strip-components=1
}
fetch_mactahoe MacTahoe-icon-theme 839848b9a8a38a92a6936e30c4abe35cc6f2546d \
    00cb36a3883e40687ade9f57a0c1dd3e14fda84b73efc69aa86e2be67f32ab0a "${mactahoe}/icons"
fetch_mactahoe MacTahoe-kde cbf6a1f71b591d143184855d62f6272ce533e7c3 \
    b8b427a036438100faeaf2204cde3e5b4e09efc1a06e7b620a072167bd6b4256 "${mactahoe}/kde"

# Airly Tiles: every Papirus app icon on an Airly squircle tile (hand-made ones in
# system_files win). Hidden; Airly and Airly Dark fall back to it.
python3 /ctx/icons.py /usr/share/icons/Papirus /usr/share/icons/Airly-Tiles
# Airly and Airly Dark: MacTahoe, without the icons that copy Apple's (mac-icons.py).
# MacTahoe's installer makes Airly, Airly-light and Airly-dark; the light variant, its
# Mac cursors and its icon cache step are left out.
mkdir -p "${mactahoe}/bin" "${mactahoe}/out"
printf '#!/bin/sh\nexit 0\n' >"${mactahoe}/bin/gtk-update-icon-cache"
chmod +x "${mactahoe}/bin/gtk-update-icon-cache"
PATH="${mactahoe}/bin:${PATH}" bash "${mactahoe}/icons/install.sh" -d "${mactahoe}/out" -n Airly
rm -rf "${mactahoe}/out/Airly-light" "${mactahoe}"/out/*/cursors "${mactahoe}"/out/*/cursors_scalable
mv -T "${mactahoe}/out/Airly" /usr/share/icons/Airly
mv -T "${mactahoe}/out/Airly-dark" /usr/share/icons/Airly-Dark
python3 /ctx/mac-icons.py /usr/share/icons/Airly /usr/share/icons/Airly-Dark \
    /usr/share/icons/Airly-Tiles /usr/share/icons/Papirus \
    /ctx/system_files/usr/share/icons/Airly-Tiles/scalable/apps \
    /ctx/system_files/usr/share/icons/hicolor \
    /ctx/system_files/usr/share/airly/icons/dark
rm -rf /usr/share/airly/icons # only the build reads them (above)
test -z "$(find /usr/share/icons/Airly /usr/share/icons/Airly-Dark -xtype l -print -quit)"
for theme in Airly Airly-Dark Airly-Tiles Airly-Tiles-Dark Airly-Tinted Airly-Tinted-Dark Airly-Clear Airly-Clear-Dark; do
    gtk-update-icon-cache -qf "/usr/share/icons/${theme}" || true
done
# Kvantum draws the Mac-style controls of Qt apps; the light and dark looks pick its variant.
python3 /ctx/kvantum.py "${mactahoe}/kde/Kvantum/MacTahoe" /usr/share/color-schemes /usr/share/Kvantum
for style in Airly AirlyDark; do
    cp "${mactahoe}/kde/LICENSE" "${mactahoe}/kde/AUTHORS" "/usr/share/Kvantum/${style}/"
done
rm -rf "${mactahoe}"
# GTK apps (Firefox, GNOME apps) get the same colours and traffic-light window buttons: the Airly
# GTK theme, made from adw-gtk3 and the colour schemes above, and the stylesheets each account
# gets at login (see gtk-look). It is the default GTK theme (zz1-airly.gschema.override).
python3 /ctx/gtk-theme.py /usr/share/themes/adw-gtk3 /usr/share/color-schemes /usr/share/themes /usr/share/airly/gtk
glib-compile-schemas /usr/share/glib-2.0/schemas

# Screenshots with the Mac's keys: Meta+Shift+3 the screen, 4 an area, 5 Spectacle's window.
python3 /ctx/mac-shortcuts.py /usr/share/applications/org.kde.spectacle.desktop

# Plain names, like a Mac: Files, Photos, Videos, Calculator, Text Editor (KWrite and KFind,
# which repeat Text Editor and search, are hidden). Flatpak apps get theirs at boot.
/usr/libexec/airly/app-names build /usr/share/applications

# The lock screen, laid out like the Mac's (usr/share/airly/lockscreen). Plasma reads it from
# the desktop shell package, so ours replaces that package's layout files; the unlocking code in
# them is KDE's 6.8 code, unchanged. If they ever fail to load, the locker falls back to its own
# built-in screen, so nobody gets locked out.
lockscreen=/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen
test -f "${lockscreen}/LockScreenUi.qml" -a -f "${lockscreen}/MainBlock.qml"
plasma="$(rpm -q --qf '%{VERSION}' plasma-desktop)"
if [[ "${plasma}" != 6.8.* ]]; then
    echo "::warning::Plasma ${plasma}: the lock screen layout is based on Plasma 6.8; check it still unlocks."
fi
install -m 0644 /usr/share/airly/lockscreen/{LockScreenUi,MainBlock,GlassClock}.qml "${lockscreen}/"
# Menus and popups from the menu bar float just below it, rounded all round (floating-popups.py
# edits two lines of the same package's applet popup; it warns and leaves it if they've changed).
python3 /ctx/floating-popups.py /usr/share/plasma/shells/org.kde.plasma.desktop/contents/applet/CompactApplet.qml

# The Welcome Center with Airly's fixes (components/welcome): KDE's 6.8.4 program built with a
# patch to its pages (Airly's own words, and no stray small icon or grey logo smudge around the
# install and App Store buttons). Its pages are compiled in, so the whole program is replaced; the package's
# other files stay. Placed after the packages above, so installing plasma-welcome can't undo it.
welcome="$(rpm -q --queryformat '%{VERSION}' plasma-welcome)"
if [[ "${welcome}" != 6.8.4 ]]; then
    echo "::warning::plasma-welcome ${welcome}: Airly's Welcome Center is built from 6.8.4; update components/welcome."
fi
mv -f /usr/libexec/airly/plasma-welcome /usr/bin/plasma-welcome
# The version under the logo on its first page.
sed -i "s/^Comment=.*/Comment=Airly OS ${AIRLY_VERSION}/" /usr/share/plasma/plasma-welcome/intro-customization.desktop
grep -qx "Comment=Airly OS ${AIRLY_VERSION}" /usr/share/plasma/plasma-welcome/intro-customization.desktop
# Its icon is Plasma's logo (start-here-kde-plasma); Airly draws its own (branding/core_icons.py).
sed -i 's/^Icon=.*/Icon=org.kde.plasma-welcome/' /usr/share/applications/org.kde.plasma-welcome.desktop
grep -q '^Icon=org.kde.plasma-welcome$' /usr/share/applications/org.kde.plasma-welcome.desktop

# The App Store with Airly's fixes (components/store): KDE's Discover 6.8.4 with working Cancel
# buttons and no waiting for the app list. The program, its library and its Flatpak part belong
# together, and Fedora's other parts load that library, so they are only used with that version.
store=/usr/libexec/airly/store
if [[ "$(rpm -q --queryformat '%{VERSION}' plasma-discover)" == 6.8.4 ]]; then
    # Not "rpm | grep -m1": grep stops at the first match, and if rpm is still writing then, pipefail
    # ends the whole build (exit 141), now and then.
    library="$(grep -m1 '/libDiscoverCommon\.so' < <(rpm -ql plasma-discover-libs))"
    backend="$(grep -m1 '/discover/flatpak-backend\.so$' < <(rpm -ql plasma-discover-flatpak))"
    cp -af "${store}"/libDiscoverCommon.so* "$(dirname "${library}")/"
    install -m 0755 "${store}/flatpak-backend.so" "${backend}"
    install -m 0755 "${store}/plasma-discover" /usr/bin/plasma-discover
else
    echo "::warning::plasma-discover isn't 6.8.4: Fedora's App Store is kept; update components/store."
fi
rm -rf "${store}"

### Icon index #################################################################
# Apps added above by hand (Orbit, Orbit Relay) put their icons here after the index was made. Every
# file in the image has the same date, so an old index looks up to date and hides them ("?").
gtk-update-icon-cache -qf /usr/share/icons/hicolor
grep -aq orbit-relay /usr/share/icons/hicolor/icon-theme.cache

### Signed updates #############################################################
# Updates are only accepted when they carry our cosign signature.
install -Dm0644 /ctx/cosign.pub /etc/pki/containers/airly-os.pub
policy=/etc/containers/policy.json
[[ -f "$policy" ]] || echo '{"default":[{"type":"insecureAcceptAnything"}],"transports":{"docker":{}}}' >"$policy"
tmp="$(mktemp)"
jq --arg key /etc/pki/containers/airly-os.pub \
    '.transports.docker["ghcr.io/smaran-prakash-jani/airly-os"] = [{"type":"sigstoreSigned","keyPath":$key,"signedIdentity":{"type":"matchRepository"}}]
     | .transports.docker["ghcr.io/smaran-prakash-jani/airly-os-nvidia"] = [{"type":"sigstoreSigned","keyPath":$key,"signedIdentity":{"type":"matchRepository"}}]' \
    "$policy" >"$tmp"
mv "$tmp" "$policy"
chmod 0644 "$policy"

### Services ###################################################################
# No usage counting.
systemctl disable rpm-ostree-countme.timer || true
# The Airly dock starts with every Plasma session.
systemctl --global enable airly-dock.service
# The AI coding tools are installed for each user at first login (see ai-tools-setup).
systemctl --global enable airly-ai-tools.service
# Every new screen gets a Mac-like scale (see display-scale).
systemctl --global enable airly-display-scale.service
# The file manager gets the Finder's look for each user, once (see finder-defaults).
systemctl --global enable airly-finder-defaults.service
# GTK apps get the Airly look for each user (see gtk-look).
systemctl --global enable airly-gtk-look.service airly-gtk-look.path
# Pixel snow after a few idle minutes (see components/screensaver).
systemctl --global enable airly-screensaver.service
# A desktop made by an older Airly OS gets the newer one's changes, once (see migrate-shell).
systemctl --global enable airly-migrate-shell.service
# Software Update looks for a new Airly OS and app updates once a day, and says so.
systemctl --global enable airly-update-check.timer
# Flatpak apps get plain names at boot and whenever they change (see app-names).
systemctl enable airly-app-names.service airly-app-names.path
# Spotify styled like Airly with Spicetify (see spotify-access and spotify-style).
# Spotify and Apple Music come from Flathub on a new computer (see first-apps).
systemctl enable airly-first-apps.service
systemctl enable airly-spotify-access.service airly-spotify-access.path
systemctl --global enable airly-spotify-style.service airly-spotify-style.path

### NVIDIA #####################################################################
if [[ "${VARIANT}" == "nvidia" ]]; then
    kernel="$(rpm -q --queryformat='%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
    # shellcheck disable=SC1091
    source /tmp/akmods-rpms/kmods/nvidia-vars
    if [[ "${KERNEL_VERSION}" != "${kernel}" ]]; then
        echo "NVIDIA modules were built for ${KERNEL_VERSION}, but the image has ${kernel}." >&2
        echo "Universal Blue has not published matching drivers yet; the last good image stays live." >&2
        exit 1
    fi
    IMAGE_NAME=kinoite /tmp/akmods-rpms/ublue-os/nvidia-install.sh
fi

### Initramfs ##################################################################
# Rebuilt so the boot splash (and, on NVIDIA, the driver) is in it.
kernel="$(rpm -q --queryformat='%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
# /root points to /var/roothome, which only exists on a booted system; dracut needs it to exist.
roothome="$(realpath -m /root)"
created_roothome=0
[[ -d "${roothome}" ]] || { mkdir -p "${roothome}"; created_roothome=1; }
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "${kernel}" --reproducible --add ostree -f "/usr/lib/modules/${kernel}/initramfs.img"
chmod 0600 "/usr/lib/modules/${kernel}/initramfs.img"
[[ "${created_roothome}" == 1 ]] && rmdir "${roothome}"

### Clean up ###################################################################
# /var belongs to the installed system, and /run is empty at boot: leave nothing from the build there.
dnf5 clean all
rm -rf /var/tmp/* /var/lib/dnf/repos /run/dnf /run/selinux-policy || true
# Xwayland's compiled-keymap cache: recreated at boot by tmpfiles (system_files/usr/lib/tmpfiles.d).
rm -rf /var/lib/xkb || true
