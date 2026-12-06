#!/usr/bin/env bash
# Boots Vanguard OS in a fast QEMU/KVM virtual machine with GPU-accelerated graphics (virgl).
#
#   scripts/vm.sh vanguard-os.iso            # live session (and installer), with a 64 GB virtual disk
#   scripts/vm.sh --disk vanguard.qcow2      # boot a system installed earlier
#
# Environment: RAM (default 6G), CPUS (4), DISK (vanguard.qcow2), RES (2560x1600),
#              HEADLESS=1 to render off-screen (view with a VNC client on localhost:5),
#              QMP=path to expose a QMP socket (screenshots, keys).
set -euo pipefail

RAM="${RAM:-6G}"
CPUS="${CPUS:-4}"
DISK="${DISK:-vanguard.qcow2}"
RES="${RES:-2560x1600}"
ISO=""

if [[ "${1:-}" == "--disk" ]]; then
    DISK="${2:?disk image}"
else
    ISO="${1:?usage: scripts/vm.sh <iso> | --disk <qcow2>}"
fi

[[ -f "$DISK" ]] || qemu-img create -f qcow2 "$DISK" 64G

# UEFI firmware; the variables file is per-VM so boot entries persist.
CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
VARS="${DISK%.*}.vars.fd"
[[ -f "$VARS" ]] || cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VARS"

args=(
    -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM"
    -drive if=pflash,format=raw,readonly=on,file="$CODE"
    -drive if=pflash,format=raw,file="$VARS"
    -drive file="$DISK",if=virtio,discard=unmap
    -device "virtio-vga-gl,xres=${RES%x*},yres=${RES#*x}"
    -device qemu-xhci -device usb-tablet -device usb-kbd
    -nic user,model=virtio-net-pci
    -device virtio-rng-pci
)
[[ -n "$ISO" ]] && args+=(-cdrom "$ISO" -boot order=d,menu=on)
[[ -n "${QMP:-}" ]] && args+=(-qmp "unix:${QMP},server,nowait")

if [[ "${HEADLESS:-0}" == "1" ]]; then
    args+=(-display egl-headless -vnc 127.0.0.1:5)  # this computer only
else
    args+=(-display gtk,gl=on)
fi

exec qemu-system-x86_64 "${args[@]}"
