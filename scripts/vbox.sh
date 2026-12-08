#!/usr/bin/env bash
# Creates (once) and starts a VirtualBox VM for trying Vanguard OS, in a window you can use.
#
#   scripts/vbox.sh vanguard-os.iso     # live session and installer
#   scripts/vbox.sh                     # start the VM again (boots the installed system once the ISO is removed)
#
# Environment: NAME ("Vanguard OS"), RAM in MB (3072), CPUS (4), DISK_GB (64).
# Leave enough free memory on this computer: if it runs out, Linux stops VirtualBox.
set -euo pipefail

# Run in a systemd scope of its own (VBoxSVC and the VM process start inside it), so a VM that runs the
# computer out of memory stops alone. Started straight from a terminal, VirtualBox lives in the terminal's
# unit, and with OOMPolicy=stop the whole terminal closes when Linux kills the VM.
if [[ -z "${VBOX_SCOPED:-}" ]] && command -v systemd-run > /dev/null; then
    exec systemd-run --user --scope --quiet --unit="vanguard-vbox-$$" env VBOX_SCOPED=1 "$0" "$@"
fi
# VBoxSVC starts the VM process, so the VM lands wherever VBoxSVC runs. One left over from a VBoxManage call
# in a terminal quits a few seconds after its last client: wait for it instead of starting the VM inside it.
for _ in $(seq 30); do
    svc="$(pgrep -x VBoxSVC | head -n 1)" || break
    grep -q 'terminal' "/proc/$svc/cgroup" 2> /dev/null || break
    sleep 1
done

NAME="${NAME:-Vanguard OS}"
RAM="${RAM:-3072}"
CPUS="${CPUS:-4}"
DISK_GB="${DISK_GB:-64}"
ISO="${1:-}"

if ! VBoxManage showvminfo "$NAME" > /dev/null 2>&1; then
    VBoxManage createvm --name "$NAME" --ostype Fedora_64 --register
    dir="$(dirname "$(VBoxManage showvminfo "$NAME" --machinereadable | sed -n 's/^CfgFile="\(.*\)"$/\1/p')")"
    # UEFI like real PCs; VMSVGA with 3D so KWin draws with OpenGL and the glass effect runs.
    VBoxManage modifyvm "$NAME" --firmware efi --memory "$RAM" --cpus "$CPUS" --vram 256 \
        --graphicscontroller vmsvga --accelerate-3d on --mouse usbtablet --usb-xhci on \
        --audio-driver default --audio-enabled on --audio-out on --nic1 nat --rtc-use-utc on \
        --boot1 dvd --boot2 disk --boot3 none --boot4 none
    VBoxManage createmedium disk --filename "$dir/$NAME.vdi" --size $((DISK_GB * 1024)) --variant Standard
    VBoxManage storagectl "$NAME" --name SATA --add sata --controller IntelAhci --portcount 2 --hostiocache on
    VBoxManage storageattach "$NAME" --storagectl SATA --port 0 --device 0 --type hdd \
        --medium "$dir/$NAME.vdi" --nonrotational on --discard on
    VBoxManage setextradata "$NAME" VBoxInternal2/EfiGraphicsResolution 1920x1200
fi

if [[ -n "$ISO" ]]; then
    VBoxManage storageattach "$NAME" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$(realpath "$ISO")"
fi

VBoxManage startvm "$NAME" --type gui
