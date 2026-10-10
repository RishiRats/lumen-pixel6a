#!/usr/bin/env bash
# ERASE an external USB disk and set it up as Lumen's build storage:
# one ext4 partition labelled "lumen", mounted at /mnt/lumen, owned by you,
# with an fstab entry (nofail, so boot doesn't hang when it's unplugged).
# Finishes with a short write/read test (512 MB) to catch flaky USB power or cables.
#
# Usage: sudo scripts/setup-build-disk.sh /dev/sdX --erase "<MODEL>"
#   <MODEL> must match `lsblk -dno MODEL /dev/sdX` exactly: a deliberate
#   speed bump against erasing the wrong disk.
set -euo pipefail

MOUNTPOINT="/mnt/lumen"
LABEL="lumen"
TEST_MB=512   # ~15 s of sustained I/O on USB 2: enough to expose power dropouts

die() { echo "error: $*" >&2; exit 1; }

[[ $# -eq 3 && "$2" == "--erase" ]] || die "usage: sudo $0 /dev/sdX --erase \"<MODEL>\""
dev=$1
want_model=$3

[[ $EUID -eq 0 ]] || die "run with sudo"
[[ -n "${SUDO_USER:-}" ]] || die "run via sudo from your normal account (the disk is chowned to you)"
[[ -b "$dev" ]] || die "$dev is not a block device"
[[ "$(lsblk -dno TYPE "$dev")" == "disk" ]] || die "$dev is a partition; pass the whole disk (e.g. /dev/sdb)"

# Safety checks: USB only, model must match, nothing mounted, not the system disk.
tran=$(lsblk -dno TRAN "$dev")
[[ "$tran" == "usb" ]] || die "$dev is on '$tran', not USB; refusing"
model=$(lsblk -dno MODEL "$dev" | sed 's/[[:space:]]*$//')
[[ "$model" == "$want_model" ]] || die "model is '$model', you passed '$want_model'; refusing"
if lsblk -no MOUNTPOINTS "$dev" | grep -q .; then
    die "something on $dev is mounted; unmount it first"
fi
root_disk=$(lsblk -no PKNAME "$(findmnt -no SOURCE / | sed 's/\[.*//')" 2>/dev/null || true)
[[ "/dev/$root_disk" != "$dev" ]] || die "$dev holds the running system; refusing"

# The disk's USB device (e.g. "3-2"), for the port-speed note and disconnect check.
disk=$(basename "$dev")
usbdev=$(readlink -f "/sys/block/$disk" | grep -oE '/[0-9]+-[0-9.]+/' | head -n1 | tr -d /)

size=$(lsblk -dno SIZE "$dev")
echo "Erasing $dev ($model, $size)..."
started=$(date '+%Y-%m-%d %H:%M:%S')

wipefs --all --quiet "$dev"
parted --script "$dev" mklabel gpt mkpart "$LABEL" ext4 1MiB 100%
udevadm settle
part=$(lsblk -lnpo NAME,TYPE "$dev" | awk '$2 == "part" { print $1; exit }')
[[ -b "$part" ]] || die "partition didn't appear"

# -m 0: no root-reserved blocks on a data-only disk.
mkfs.ext4 -q -F -L "$LABEL" -m 0 "$part"

# Make udev record the new label now. Otherwise systemd sees the fstab entry's
# device (/dev/disk/by-label/lumen) as missing and unmounts /mnt/lumen right
# after daemon-reload.
udevadm trigger --settle "$part"
[[ -e "/dev/disk/by-label/$LABEL" ]] || die "udev didn't pick up the '$LABEL' label"

if ! grep -q "LABEL=$LABEL " /etc/fstab; then
    cp /etc/fstab "/etc/fstab.bak-lumen-$(date +%Y%m%d%H%M%S)"
    echo "LABEL=$LABEL $MOUNTPOINT ext4 defaults,noatime,nofail,x-systemd.device-timeout=10s 0 2" >> /etc/fstab
fi
systemctl daemon-reload

# Mount through fstab, after the reload, so systemd tracks it properly.
mkdir -p "$MOUNTPOINT"
mount "$MOUNTPOINT"
findmnt -n "$MOUNTPOINT" >/dev/null || die "$MOUNTPOINT didn't stay mounted"
chown "$SUDO_USER": "$MOUNTPOINT"

echo "Write/read test (${TEST_MB} MB, bypassing the page cache)..."
testfile="$MOUNTPOINT/.lumen-speedtest"
t0=$(date +%s.%N)
sudo -u "$SUDO_USER" dd if=/dev/zero of="$testfile" bs=4M count=$(( TEST_MB / 4 )) oflag=direct status=none
t1=$(date +%s.%N)
dd if="$testfile" of=/dev/null bs=4M iflag=direct status=none
t2=$(date +%s.%N)
rm -f "$testfile"
awk -v mb="$TEST_MB" -v a="$t0" -v b="$t1" -v c="$t2" \
    'BEGIN { printf "  write %.0f MB/s, read %.0f MB/s\n", mb / (b - a), mb / (c - b) }'
echo "  (ext4 initialises the new filesystem in the background for a few minutes"
echo "   after formatting, so these numbers are lower than the disk's real speed.)"
speed=$(cat "/sys/bus/usb/devices/${usbdev:-none}/speed" 2>/dev/null || echo "?")
if [[ "$speed" == "480" ]]; then
    echo "  Note: the disk is on a USB 2.0 port (480 Mbit/s). Use a USB 3 port if it supports it."
fi

# Only this disk's own USB device counts (a phone replugged meanwhile must not).
if journalctl -k --since "$started" --no-pager \
        | grep -qE "usb ${usbdev:-none}: USB disconnect|I/O error, dev $disk|device offline error, dev $disk"; then
    echo "WARNING: the disk disconnected or errored during setup. Power/cable problem:"
    echo "  use a laptop USB 3 port directly (no hub), a Y-cable or powered enclosure."
    exit 3
fi

echo
echo "Ready: $part mounted at $MOUNTPOINT, owned by $SUDO_USER, in /etc/fstab (nofail)."
echo "Use it with: LUMEN_WORK=$MOUNTPOINT scripts/build-shell.sh"
