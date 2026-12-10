#!/usr/bin/env bash
# Deploy NetHunter Pro to the phone WITHOUT flashing anything (DECISIONS 069).
#
# The live system's root is a loop device backed by a plain file:
#     /dev/sda27 on /userdata        (109G, ext4, rw)
#     /dev/loop0 on /   <- /userdata/rootfs.img
# The running system can therefore see and write the filesystem that holds its
# own root. So we build the new root as a SECOND file beside the first and
# switch by renaming -- no `fastboot flash userdata`, no wipe, and the working
# Lumen install stays on the device as the rollback.
#
# It also moves image assembly onto the phone, which has far more room than the
# build laptop (73G free vs ~25G), and lets the new image reuse the GSI that is
# already sitting in /userdata.
#
# Two steps, deliberately separate:
#   assemble  -- non-destructive: builds /userdata/rootfs-nethunter.img
#   --switch  -- the only destructive-ish act: renames the images and reboots
#
# sudo on the phone: by default this runs through `ssh -t` so you type the
# password yourself. Set PHONE_SUDO_PASS to run unattended (Droidian's default
# is 1234; rootfs/README.md says to change it, and when you do, this still
# works).
#
# Usage: scripts/deploy-nethunter.sh <grafted tarball> [--switch] [host]
set -euo pipefail

HOST=${HOST:-10.15.19.82}
USER_ON_PHONE=${USER_ON_PHONE:-droidian}
IMG_SIZE=${IMG_SIZE:-16G}
# Halium's initrd carries e2fsprogs 1.43.4 and cannot mount newer ext4
# features; same constraint as scripts/make-userdata.sh.
EXT4_OFF='^orphan_file,^metadata_csum_seed,^large_dir'

die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "==== $* ===="; }

switch=0
args=()
for a in "$@"; do
    case "$a" in
        --switch) switch=1 ;;
        *) args+=("$a") ;;
    esac
done
[[ ${#args[@]} -ge 1 ]] || die "usage: $0 <grafted tarball> [--switch] [host]"
tarball=${args[0]}
[[ ${#args[@]} -ge 2 ]] && HOST=${args[1]}
[[ -f "$tarball" ]] || die "missing tarball $tarball"

ssh_opts=(-o ConnectTimeout=10 -o StrictHostKeyChecking=no)
remote="$USER_ON_PHONE@$HOST"
base=$(basename "$tarball")

# Run a privileged script on the phone, reading it from stdin. Interactive by
# default; non-interactive when PHONE_SUDO_PASS is set.
remote_sudo() {
    if [[ -n "${PHONE_SUDO_PASS:-}" ]]; then
        { printf '%s\n' "$PHONE_SUDO_PASS"; cat; } \
            | ssh "${ssh_opts[@]}" "$remote" "sudo -S -p '' sh -s"
    else
        ssh -t "${ssh_opts[@]}" "$remote" "sudo sh -s"
    fi
}

ping -c1 -W3 "$HOST" >/dev/null 2>&1 || die "$HOST unreachable.
The NCM gadget comes up as a USB ethernet device on the host; if it is wedged,
cold-boot the phone before USB tests (see the lumen-usb-coldboot note)."

step "copy $base to the phone"
# /userdata is root-owned, so land it in the user's home (on the 48G root) and
# let the privileged step move it.
# shellcheck disable=SC2029  # $base must expand locally; that is the point
if ssh "${ssh_opts[@]}" "$remote" "[ -f \"\$HOME/$base\" ]"; then
    echo "already present in ~/, skipping copy"
else
    scp "${ssh_opts[@]}" "$tarball" "$remote:~/$base"
fi

step "assemble /userdata/rootfs-nethunter.img on the phone"
# shellcheck disable=SC2087  # deliberately expanded locally before sending
remote_sudo <<REMOTE
set -eu
img=/userdata/rootfs-nethunter.img
tar=/home/$USER_ON_PHONE/$base

[ -f "\$tar" ] || { echo "error: \$tar missing"; exit 1; }

avail=\$(df -BG --output=avail /userdata | tail -1 | tr -dc '0-9')
echo "/userdata free: \${avail}G"
[ "\$avail" -ge 20 ] || { echo "error: want >=20G free on /userdata"; exit 1; }

if [ -f "\$img" ]; then
    echo "\$img exists already -- remove it first if you want a rebuild"
    exit 1
fi

echo "mkfs.ext4 $IMG_SIZE"
mkfs.ext4 -q -F -L nethunter -O '$EXT4_OFF' "\$img" $IMG_SIZE

mnt=\$(mktemp -d)
loop=\$(losetup --find --show "\$img")
mount "\$loop" "\$mnt"
trap 'umount "\$mnt" 2>/dev/null || true; losetup -d "\$loop" 2>/dev/null || true; rmdir "\$mnt" 2>/dev/null || true' EXIT

echo "extracting (this takes a while)"
tar --same-owner --numeric-owner -xpJf "\$tar" -C "\$mnt"

# The initrd needs the GSI NEXT TO rootfs.img (it is, already) and the LXC
# config points at a copy INSIDE the rootfs. Reuse the one on the device
# instead of transferring 437MB again.
echo "GSI into the image"
mkdir -p "\$mnt/var/lib/lxc/android"
cp /userdata/android-rootfs.img "\$mnt/var/lib/lxc/android/android-rootfs.img"
chown 0:0 "\$mnt/var/lib/lxc/android/android-rootfs.img"
chmod 644 "\$mnt/var/lib/lxc/android/android-rootfs.img"

sync
echo "assembled: \$(du -h "\$img" | cut -f1) at \$img"
REMOTE

if [[ "$switch" -eq 0 ]]; then
    cat <<MSG

==== assembled, NOT switched ====
Nothing destructive has happened: the phone still boots Lumen.

To switch (renames the images and reboots):
    scripts/deploy-nethunter.sh $tarball --switch

To roll back afterwards, from a shell on the phone:
    sudo mv /userdata/rootfs.img /userdata/rootfs-nethunter.img
    sudo mv /userdata/rootfs-lumen.img /userdata/rootfs.img
    sudo reboot
If NetHunter Pro does not boot far enough to give you a shell, the initrd's
panic rescue serves telnet on 192.168.2.15 (see rootfs/README.md); failing
that, boot a known-good image with \`fastboot boot\`.
MSG
    exit 0
fi

step "switch the active root and reboot"
echo "This renames /userdata/rootfs.img -> rootfs-lumen.img and makes"
echo "NetHunter Pro the booting root. Lumen stays on the device."
read -r -p "Type 'switch' to continue: " confirm
[[ "$confirm" == "switch" ]] || die "aborted"

remote_sudo <<'REMOTE'
set -eu
[ -f /userdata/rootfs-nethunter.img ] || { echo "error: no rootfs-nethunter.img"; exit 1; }
[ -f /userdata/rootfs.img ] || { echo "error: no rootfs.img"; exit 1; }
mv /userdata/rootfs.img /userdata/rootfs-lumen.img
mv /userdata/rootfs-nethunter.img /userdata/rootfs.img
sync
echo "switched. rebooting."
( sleep 2; reboot ) >/dev/null 2>&1 &
REMOTE

echo
echo "rebooting into NetHunter Pro. Lumen is at /userdata/rootfs-lumen.img."
