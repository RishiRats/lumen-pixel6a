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
# Usage: scripts/make-userdata.sh <rootfs.img> <out userdata-sparse.img>
set -euo pipefail

SIZE=12G
IMG2SIMG=${IMG2SIMG:-$HOME/lumen-work/kernel-bluejay/prebuilts/kernel-build-tools/linux-x86/bin/img2simg}

die() { echo "error: $*" >&2; exit 1; }
[[ $# -eq 2 ]] || die "usage: $0 <rootfs.img> <out userdata-sparse.img>"
rootfs=$1 out=$2
[[ -x "$IMG2SIMG" ]] || die "img2simg not found (set IMG2SIMG)"

raw="${out%.img}-raw.img"
mnt=$(mktemp -d)
cleanup() { mountpoint -q "$mnt" && { fusermount3 -u "$mnt" 2>/dev/null || fusermount -u "$mnt"; }; rmdir "$mnt"; rm -f "$raw"; }
trap cleanup EXIT

mkfs.ext4 -q -F -L userdata -O ^orphan_file,^metadata_csum_seed,^large_dir "$raw" "$SIZE"
fuse2fs "$raw" "$mnt" -o fakeroot >/dev/null 2>&1
cp --sparse=always "$rootfs" "$mnt/rootfs.img"
chown 0:0 "$mnt/rootfs.img"; chmod 644 "$mnt/rootfs.img"
sync
fusermount3 -u "$mnt" 2>/dev/null || fusermount -u "$mnt"
e2fsck -fn "$raw" >/dev/null 2>&1 || die "userdata filesystem check failed"

want=$(sha256sum "$rootfs" | cut -d' ' -f1)
got=$(debugfs -R "dump /rootfs.img /dev/stdout" "$raw" 2>/dev/null | sha256sum | cut -d' ' -f1)
[[ "$got" == "$want" ]] || die "rootfs.img inside userdata doesn't match"

"$IMG2SIMG" "$raw" "$out"
echo "built $out ($(du -h "$out" | cut -f1)), rootfs sha256 $want"
