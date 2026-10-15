#!/usr/bin/env bash
# Build Lumen's Stage 1 rootfs.img from Droidian's prebuilt rootfs, rootless
# (fuse2fs -o fakeroot). See rootfs/README.md and DECISIONS 017/018.
#
#   1. copy Droidian's rootfs.img and grow it (it ships 100% full)
#   2. replace the API 33 android-rootfs.img with our pinned Halium 16 GSI
#   3. authorize an SSH public key for the `droidian` user
#   4. stage the Droidian devtools bundle (openssh-server, ...), installed on
#      first boot through systemd's offline update (/system-update)
#   5. copy rootfs/overlay/ in: lumen-usb-net (NCM USB networking),
#      lumen-android-prepare (vendor partition + vendor_dlkm modules), and mask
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
ln -sf /etc/systemd/system/lumen-android-prepare.service \
    "$mnt/etc/systemd/system/multi-user.target.wants/lumen-android-prepare.service"
ln -sf /dev/null "$mnt/etc/systemd/system/usb-tethering.service"

echo "6/7 Android container config (measured fixes, see DECISIONS 021)"
cfg=$mnt/var/lib/lxc/android/config
[[ -f "$cfg" ]] || die "no $cfg in the rootfs"
if ! grep -q "Lumen:" "$cfg"; then
    cat >> "$cfg" <<'LXCCFG'

# ---- Lumen fixes, all measured on bluejay 2026-10-15 (DECISIONS 021) --------
# Lumen: this kernel has no IPC_NS and no USER_NS. CONFIG_IPC_NS needs SYSVIPC,
# and both SYSVIPC and USER_NS are KMI poison on Tensor: enabling them shifts
# core struct CRCs and then no stock vendor module loads at all. LXC clones ipc
# by default, which fails with "Invalid argument - Failed to clone a new set of
# namespaces", so name the namespaces explicitly. Android uses binder, not
# SysV IPC, so nothing is lost. (lxc.namespace.keep did NOT work; this does.)
#
# Lumen: and NO pid namespace either (DECISIONS 022). mali_kbase stores the GPU
# client's GLOBAL tgid in the kbase context, then looks it up with
# find_get_pid(), which is get_pid(find_vpid(nr)) -- resolved in the CALLER's
# pid namespace. Those agree only in the init pid namespace. Inside one, the
# lookup returns NULL and the Pixel platform glue dereferences it unchecked:
#   gpu_dvfs_kctx_init+0x50  ldr x9, [x8, #2104]   x8 = NULL  -> kernel oops
# which is what reset the phone on every container start. Any container process
# opening /dev/mali0 hits it, so the GPU is unusable with a private pid ns.
lxc.namespace.clone = mnt uts net

# Lumen: lxc.autodev = 0 over a bare tmpfs /dev leaves no device nodes, so LXC
# cannot set up init's stdio -- "Can't open /dev/null", then init dies on
# SIGHUP. Bind the host nodes in.
lxc.mount.entry = /dev/null dev/null none bind,create=file 0 0
lxc.mount.entry = /dev/zero dev/zero none bind,create=file 0 0
lxc.mount.entry = /dev/full dev/full none bind,create=file,optional 0 0
lxc.mount.entry = /dev/random dev/random none bind,create=file,optional 0 0
lxc.mount.entry = /dev/urandom dev/urandom none bind,create=file,optional 0 0

# Lumen: Android init reboots the HOST when a HAL fails fatally (InitFatalReboot
# -> "Reboot ending, jumping to kernel"), which cost several debugging sessions
# while graphics is broken. Dropping sys_boot makes that reboot(2) fail instead.
# NOTE: observed 2026-10-15 that this alone did not stop every reset, so keep
# lxc@android disabled until the graphics stack is understood.
lxc.cap.drop = mac_admin mac_override sys_boot
LXCCFG
fi

echo "7/7 keep the Android container OFF by default, via a stub unit"
# Starting the container at boot while the composer HAL crash-loops resets the
# phone, and the fallback boot (stock boot partition + our userdata) lands in
# recovery -- i.e. an unusable image. Until graphics works, Lumen boots without
# it and the container is started by hand:
#     sudo /usr/local/sbin/lumen-android-prepare && sudo lxc-start -n android
rm -f "$mnt/etc/systemd/system/multi-user.target.wants/lxc@android.service"
# ...but six units Require= lxc@android (android-service@*, phosh via
# android-service@hwcomposer, android_boot_completed, droidian-lmk-disable,
# droidian-wcnss-enable, droidian_boot_completed, mtp-configfs@rndis), so
# merely dropping the wants symlink still lets them pull the container in, and
# masking it makes phosh unstartable. The overlay ships a no-op stub unit at
# /etc/systemd/system/lxc@android.service that shadows Droidian's and satisfies
# all of them without starting anything (DECISIONS 025). Keep it enabled so the
# dependents resolve.
ln -sf /etc/systemd/system/lxc@android.service \
    "$mnt/etc/systemd/system/multi-user.target.wants/lxc@android.service"

sync
cleanup; trap - EXIT
e2fsck -fn "$out" >/dev/null 2>&1 || die "filesystem check failed on $out"
echo "built $out ($(du -h "$out" | cut -f1) used of $SIZE), sha256 $(sha256sum "$out" | cut -d' ' -f1)"
