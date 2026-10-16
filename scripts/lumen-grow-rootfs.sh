#!/bin/bash
# Grow Lumen's root filesystem to fill (most of) userdata.
#
# The rootfs ships as an 8 GB image file, /userdata/rootfs.img, loop-mounted as
# /. The userdata partition is ~109 GB, so the image is the only thing standing
# between the phone and the rest of the flash: at 8 GB it hits 90% full with a
# handful of apps, Flatpak installs fail with "lack of storage", and GNOME
# Usage reports nonsense (it sums the pile of loop devices).
#
# The image is sparse, so growing it costs nothing until the space is used, and
# ext4 grows online -- no reboot, no unmount.
#
# Run on the phone as root:  lumen-grow-rootfs.sh [SIZE]   (default 48G)
set -euo pipefail

SIZE=${1:-48G}
IMG=/userdata/rootfs.img
LOOP=$(losetup -j "$IMG" -O NAME --noheadings | tr -d ' ')

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -f "$IMG" ] || { echo "no $IMG -- is this a Lumen rootfs?"; exit 1; }
[ -n "$LOOP" ] || { echo "$IMG is not attached to a loop device"; exit 1; }
command -v resize2fs >/dev/null || { echo "install e2fsprogs first"; exit 1; }

echo "before: $(df -h / | tail -1)"
# Leave room on userdata: refuse if the target would not fit in what is free.
free_kb=$(df -k --output=avail /userdata | tail -1)
want_kb=$(numfmt --from=iec "$SIZE" | awk '{print int($1/1024)}')
have_kb=$(stat -c %s "$IMG" | awk '{print int($1/1024)}')
if [ "$((want_kb - have_kb))" -gt "$free_kb" ]; then
    echo "refusing: $SIZE needs $((want_kb - have_kb)) KiB more than userdata has free ($free_kb KiB)"
    exit 1
fi

truncate -s "$SIZE" "$IMG"
losetup -c "$LOOP"
resize2fs "$LOOP"
echo "after:  $(df -h / | tail -1)"
