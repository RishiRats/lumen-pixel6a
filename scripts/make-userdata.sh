#!/usr/bin/env bash
# Wrap rootfs.img in a flashable userdata image (sparse ext4), rootless.
#
# The 6a has no recovery we can use to push /data/rootfs.img, so we flash a
# small ext4 userdata containing it; Halium's initrd grows the filesystem to
# fill the partition on first boot (resize_userdata_if_needed).
#
# The initrd's e2fsprogs is 1.43.4: don't enable newer ext4 features.
# mkfs.ext4 -d fails on the 8G sparse rootfs ("Ext2 file too big"), so the
# file is copied in through fuse2fs instead.
#
# The Android GSI must sit NEXT TO rootfs.img, not only inside it: Halium's
# identify_file_layout() sets file_layout="halium" whenever /tmpmnt/rootfs.img
# exists, and that branch mounts the Android image from
# /tmpmnt/android-rootfs.img. With the GSI only at
# /var/lib/lxc/android/android-rootfs.img inside the rootfs, the initrd logs
# "WARNING: Failed to mount Android system.img", reports API level 0 and
# "device is unknown", and the boot dies after switch_root (seen 2026-10-15).
#
# Usage: scripts/make-userdata.sh <rootfs.img> <out userdata-sparse.img> [android-rootfs.img]
#        (the GSI defaults to the copy inside <rootfs.img>)
set -euo pipefail

SIZE=12G
IMG2SIMG=${IMG2SIMG:-$HOME/lumen-work/kernel-bluejay/prebuilts/kernel-build-tools/linux-x86/bin/img2simg}

die() { echo "error: $*" >&2; exit 1; }
[[ $# -ge 2 ]] || die "usage: $0 <rootfs.img> <out userdata-sparse.img> [android-rootfs.img]"
rootfs=$1 out=$2 gsi=${3:-}
[[ -x "$IMG2SIMG" ]] || die "img2simg not found (set IMG2SIMG)"

raw="${out%.img}-raw.img"
mnt=$(mktemp -d)
rmnt=$(mktemp -d)
unmount() { mountpoint -q "$1" && { fusermount3 -u "$1" 2>/dev/null || fusermount -u "$1"; }; }
cleanup() { unmount "$mnt"; unmount "$rmnt"; rmdir "$mnt" "$rmnt"; rm -f "$raw"; }
trap cleanup EXIT

mkfs.ext4 -q -F -L userdata -O ^orphan_file,^metadata_csum_seed,^large_dir "$raw" "$SIZE"
fuse2fs "$raw" "$mnt" -o fakeroot >/dev/null 2>&1
cp --sparse=always "$rootfs" "$mnt/rootfs.img"
chown 0:0 "$mnt/rootfs.img"; chmod 644 "$mnt/rootfs.img"

# Android GSI alongside it (see the header). Default: the copy make-rootfs.sh
# already placed inside the rootfs, so both locations hold the same image.
if [[ -z "$gsi" ]]; then
    fuse2fs "$rootfs" "$rmnt" -o ro >/dev/null 2>&1 || die "couldn't mount $rootfs to read the GSI"
    inner=$rmnt/var/lib/lxc/android/android-rootfs.img
    [[ -f "$inner" ]] || die "no android-rootfs.img inside $rootfs (pass one as \$3)"
    cp --sparse=always "$inner" "$mnt/android-rootfs.img"
    unmount "$rmnt"
else
    [[ -f "$gsi" ]] || die "$gsi not found"
    cp --sparse=always "$gsi" "$mnt/android-rootfs.img"
fi
chown 0:0 "$mnt/android-rootfs.img"; chmod 644 "$mnt/android-rootfs.img"
sync
fusermount3 -u "$mnt" 2>/dev/null || fusermount -u "$mnt"
e2fsck -fn "$raw" >/dev/null 2>&1 || die "userdata filesystem check failed"

want=$(sha256sum "$rootfs" | cut -d' ' -f1)
got=$(debugfs -R "dump /rootfs.img /dev/stdout" "$raw" 2>/dev/null | sha256sum | cut -d' ' -f1)
[[ "$got" == "$want" ]] || die "rootfs.img inside userdata doesn't match"

# the initrd will mount this one, so prove it is there and intact
gsi_sz=$(debugfs -R "stat /android-rootfs.img" "$raw" 2>/dev/null | sed -n 's/^Size: \([0-9]*\).*/\1/p' | head -1)
[[ -n "$gsi_sz" && "$gsi_sz" -gt 100000000 ]] || die "android-rootfs.img missing or too small inside userdata (got '${gsi_sz:-none}')"

"$IMG2SIMG" "$raw" "$out"
echo "built $out ($(du -h "$out" | cut -f1)), rootfs sha256 $want, GSI $gsi_sz bytes"
