#!/usr/bin/bash
# Turns an Airly OS image into a live session with an installer.
# Used only to build the ISO (see .github/workflows/build-iso.yml); never part of the installed system.
# Adapted from Titanoboa's Bazzite example (github.com/ublue-os/titanoboa, Apache-2.0).
set -exo pipefail

: "${IMAGE_REF:?}"      # e.g. ghcr.io/smaran-prakash-jani/airly-os
: "${IMAGE_TAG:=latest}"
: "${VARIANT:=main}"
SRC=/src

mkdir -p "$(realpath /root)"
# bwrap (used by flatpak) writes to /proc/sys, which is read-only during the build.
mount -o remount,rw /proc/sys

### Apps the installer copies onto the new system ##############################
curl --retry 3 -Lo /etc/flatpak/remotes.d/flathub.flatpakrepo https://dl.flathub.org/repo/flathub.flatpakrepo
xargs -r flatpak install -y --noninteractive <"$SRC/flatpaks"

### The system the installer puts on disk (so installing works offline) ########
podman pull "${IMAGE_REF}:${IMAGE_TAG}"

### Live boot ##################################################################
dnf5 -y install dracut-live livesys-scripts
kernel="$(rpm -q --queryformat='%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
DRACUT_NO_XATTR=1 dracut -v --force --zstd --reproducible --no-hostonly \
    --add "dmsquash-live dmsquash-live-autooverlay" \
    "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"
sed -i 's/^livesys_session=.*/livesys_session=kde/' /etc/sysconfig/livesys
systemctl enable livesys.service livesys-late.service

### Installer ##################################################################
# The installer works in /mnt/sysroot. On an image-based system /mnt is a link to /var/mnt, and
# systemd-tmpfiles (262) then takes the two names for different places and refuses to label the new
# home folder, which stops the installation. In the live session /mnt is a real folder.
if [[ -L /mnt ]]; then
    rm /mnt
    mkdir /mnt
fi
[[ "$(realpath /mnt)" == /mnt ]]
dnf5 -y install --enable-repo=fedora-cisco-openh264 --allowerasing \
    firefox anaconda-live libblockdev-{btrfs,lvm,dm}
mkdir -p /var/lib/rpm-state # needed by the Anaconda web UI

cat >/etc/anaconda/profile.d/airly.conf <<'EOF'
# Anaconda profile for Airly OS
[Profile]
profile_id = airly

[Profile Detection]
os_id = airly

[Network]
default_on_boot = FIRST_WIRED_WITH_LINK

[Bootloader]
efi_dir = fedora
menu_auto_hide = True

[Storage]
default_scheme = BTRFS
btrfs_compression = zstd:1
default_partitioning =
    /     (min 1 GiB, max 70 GiB)
    /home (min 500 MiB, free 50 GiB)
    /var  (btrfs)

[User Interface]
custom_stylesheet = /usr/share/anaconda/pixmaps/fedora.css
hidden_spokes =
    NetworkSpoke
    PasswordSpoke
hidden_webui_pages =
    root-password
    network

[Localization]
use_geolocation = False
EOF

source /etc/os-release
echo "Airly OS ${IMAGE_VERSION:-0.1} (Fedora ${VERSION_ID} base)" >/etc/system-release

mkdir -p /usr/share/anaconda/post-scripts
cat >>/usr/share/anaconda/interactive-defaults.ks <<EOF

%pre --erroronfail
mkdir -p /tmp/airly-install-logs
%end

# Remove the EFI dir; must match efi_dir in the profile.
%pre-install --erroronfail
rm -rf /mnt/sysroot/boot/efi/EFI/fedora
%end

ostreecontainer --url=${IMAGE_REF}:${IMAGE_TAG} --transport=containers-storage --no-signature-verification
%include /usr/share/anaconda/post-scripts/airly-updates.ks
%include /usr/share/anaconda/post-scripts/airly-flatpaks.ks
EOF

# After install, track the signed image in the registry, so updates are verified.
cat >/usr/share/anaconda/post-scripts/airly-updates.ks <<EOF
%post --erroronfail --log=/tmp/airly-install-logs/updates.log
sed -i 's|container-image-reference=.*|container-image-reference=ostree-image-signed:docker://${IMAGE_REF}:${IMAGE_TAG}|' /ostree/deploy/default/deploy/*.origin
systemctl disable flatpak-add-fedora-repos.service || :
%end
EOF

# Copy the Flatpak apps from the live session onto the new system.
cat >/usr/share/anaconda/post-scripts/airly-flatpaks.ks <<'EOF'
%post --erroronfail --nochroot --log=/tmp/airly-install-logs/flatpaks.log
deployment="$(ostree rev-parse --repo=/mnt/sysimage/ostree/repo ostree/0/1/0)"
target="/mnt/sysimage/ostree/deploy/default/deploy/$deployment.0/var/lib/"
mkdir -p "$target"
rsync -aAXUHKP --filter='-x security.selinux' /var/lib/flatpak "$target"
# Not on the ISO, as their makers don't allow copies: installed at the first start with internet
# (airly-first-apps.service).
mkdir -p "$target/airly"
printf '%s\n' com.spotify.Client sh.cider.Cider >"$target/airly/first-apps"
%end
EOF

cat >>/etc/anaconda/conf.d/anaconda.conf <<'EOF'
[Payload]
flatpak_remote = flathub https://dl.flathub.org/repo/
EOF

# NVIDIA: queue Universal Blue's driver signing key for Secure Boot enrolment.
# On the first reboot, the blue MOK screen asks for the password "universalblue".
if [[ "${VARIANT}" == "nvidia" ]]; then
    dnf5 -y install --setopt=install_weak_deps=0 mokutil
    mkdir -p /usr/share/airly-os
    curl --retry 3 -Lo /usr/share/airly-os/akmods-ublue.der \
        https://github.com/ublue-os/akmods/raw/main/certs/public_key.der
    echo '%include /usr/share/anaconda/post-scripts/airly-secureboot.ks' >>/usr/share/anaconda/interactive-defaults.ks
    cat >/usr/share/anaconda/post-scripts/airly-secureboot.ks <<'EOF'
%post --nochroot --log=/tmp/airly-install-logs/secureboot.log
if [[ -d /sys/firmware/efi && -f /usr/share/airly-os/akmods-ublue.der ]]; then
    mokutil --timeout -1 || :
    echo -e "universalblue\nuniversalblue" | mokutil --import /usr/share/airly-os/akmods-ublue.der || :
fi
%end
EOF
fi

### ISO boot files #############################################################
dnf5 -y install grub2-efi-x64-cdboot xorriso isomd5sum
mkdir -p /boot/efi
cp -av /usr/lib/efi/*/*/EFI /boot/efi/
cp -v /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi

label="Airly-OS"
kargs="quiet rhgb root=live:CDLABEL=${label} enforcing=0 rd.live.image"
if [[ "${VARIANT}" == "nvidia" ]]; then
    kargs="${kargs} rd.driver.blacklist=nouveau modprobe.blacklist=nouveau nvidia-drm.modeset=1"
fi
mkdir -p /usr/lib/bootc-image-builder
cat >/usr/lib/bootc-image-builder/iso.yaml <<EOF
label: "${label}"
grub2:
  default: 0
  timeout: 5
  entries:
    - name: "Try or install Airly OS"
      linux: "/images/pxeboot/vmlinuz ${kargs}"
      initrd: "/images/pxeboot/initrd.img"
    - name: "Try or install Airly OS (basic graphics)"
      linux: "/images/pxeboot/vmlinuz quiet rhgb root=live:CDLABEL=${label} enforcing=0 rd.live.image nomodeset"
      initrd: "/images/pxeboot/initrd.img"
EOF

### Live session tweaks ########################################################
rm -f /etc/localtime
systemd-firstboot --timezone UTC

# ostree needs more room in /var/tmp than the live overlay gives it.
rm -rf /var/tmp || :
mkdir -p /var/tmp
cat >/etc/systemd/system/var-tmp.mount <<'EOF'
[Unit]
Description=Larger tmpfs for /var/tmp on the live system

[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=50%%,nr_inodes=1m,x-systemd.graceful-option=usrquota

[Install]
WantedBy=local-fs.target
EOF
systemctl enable var-tmp.mount

# No background updates or setup jobs in a live session (only the ones this image has).
for s in rpm-ostreed-automatic.timer bootc-fetch-apply-updates.timer uupd.timer bootloader-update.service \
    ublue-system-setup.service ublue-os-media-automount.service check-sb-key.service; do
    if [[ -e "/usr/lib/systemd/system/$s" || -e "/etc/systemd/system/$s" ]]; then
        systemctl disable "$s" || :
    fi
done
# grub-boot-success marks a boot as good in the boot menu, which a live USB does not have.
for s in ublue-flatpak-manager.service ublue-user-setup.service podman-auto-update.timer airly-ai-tools.service \
    grub-boot-success.timer airly-update-check.timer; do
    if [[ -e "/usr/lib/systemd/user/$s" || -e "/etc/systemd/user/$s" ]]; then
        systemctl --global disable "$s" || :
    fi
done

# Put the installer first in the dock, and skip the wallet prompt.
sed -i 's|^Launchers=|Launchers=applications:liveinst.desktop,|' /etc/xdg/airlydockrc
grep -q '^Launchers=applications:liveinst.desktop,' /etc/xdg/airlydockrc
mkdir -p /etc/skel/.config
printf '[Wallet]\nEnabled=false\n' >/etc/skel/.config/kwalletrc

dnf5 clean all
