#!/usr/bin/env bash
# Build Lumen's Stage 1 rootfs.img from Droidian's prebuilt rootfs, rootless
# (fuse2fs -o fakeroot). See rootfs/README.md and DECISIONS 017/018.
#
#   1. copy Droidian's rootfs.img and grow it (it ships 100% full)
#   2. replace the API 33 android-rootfs.img with our pinned Halium 16 GSI
#   3. authorize an SSH public key for the `droidian` user
#   4. stage the Droidian devtools bundle (openssh-server, ...), installed on
#      first boot through systemd's offline update (/system-update)
#   5. copy rootfs/overlay/ in: lumen-usb-net (NCM USB networking), and mask
#      Droidian's RNDIS-only usb-tethering
#
# Usage: scripts/make-rootfs.sh <out rootfs.img> [ssh pubkey]
set -euo pipefail

SIZE=8G
DROIDIAN=$HOME/lumen-work/droidian/101.20251130
SRC_IMG=$DROIDIAN/data/rootfs.img
DEVTOOLS=$DROIDIAN/payload.tar
GSI=$HOME/lumen-work/halium/gsi-98/system/var/lib/lxc/android/android-rootfs.img
GSI_SHA256=$(sha256sum "$GSI" | cut -d' ' -f1)
DROIDIAN_UID=32011

die() { echo "error: $*" >&2; exit 1; }
[[ $# -ge 1 ]] || die "usage: $0 <out rootfs.img> [ssh pubkey]"
out=$1
pubkey=${2:-$HOME/.ssh/id_ed25519.pub}
repo=$(cd "$(dirname "$0")/.." && pwd)
for f in "$SRC_IMG" "$DEVTOOLS" "$GSI" "$pubkey"; do [[ -f "$f" ]] || die "missing $f"; done

mnt=$(mktemp -d)
cleanup() { mountpoint -q "$mnt" && { fusermount3 -u "$mnt" 2>/dev/null || fusermount -u "$mnt"; }; rmdir "$mnt"; }
trap cleanup EXIT

echo "1/5 copy + grow to $SIZE"
cp --sparse=always "$SRC_IMG" "$out"
e2fsck -fy "$out" >/dev/null 2>&1 || [[ $? -le 1 ]] || die "e2fsck failed on source image"
truncate -s "$SIZE" "$out"
resize2fs "$out" "$SIZE" >/dev/null 2>&1
fuse2fs "$out" "$mnt" -o fakeroot >/dev/null 2>&1

echo "2/5 Halium 16 GSI"
a=$mnt/var/lib/lxc/android/android-rootfs.img
rm -f "$a"; cp "$GSI" "$a"; chown 0:0 "$a"; chmod 644 "$a"
[[ "$(sha256sum "$a" | cut -d' ' -f1)" == "$GSI_SHA256" ]] || die "GSI copy mismatch"

echo "3/5 SSH key ($pubkey)"
ssh=$mnt/home/droidian/.ssh
mkdir -p "$ssh"; cp "$pubkey" "$ssh/authorized_keys"
chown -R "$DROIDIAN_UID:$DROIDIAN_UID" "$ssh"; chmod 700 "$ssh"; chmod 600 "$ssh/authorized_keys"

echo "4/5 devtools bundle"
(cd "$mnt" && tar --same-owner -xpf "$DEVTOOLS")

echo "5/5 Lumen overlay"
(cd "$repo/rootfs/overlay" && find . -type f) | while read -r f; do
    install -D -o 0 -g 0 -m "$(stat -c %a "$repo/rootfs/overlay/$f")" \
        "$repo/rootfs/overlay/$f" "$mnt/$f"
done
ln -sf /etc/systemd/system/lumen-usb-net.service \
    "$mnt/etc/systemd/system/multi-user.target.wants/lumen-usb-net.service"
ln -sf /dev/null "$mnt/etc/systemd/system/usb-tethering.service"

sync
cleanup; trap - EXIT
e2fsck -fn "$out" >/dev/null 2>&1 || die "filesystem check failed on $out"
echo "built $out ($(du -h "$out" | cut -f1) used of $SIZE), sha256 $(sha256sum "$out" | cut -d' ' -f1)"
