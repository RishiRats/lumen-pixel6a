#!/usr/bin/env bash
# Build NetHunter Pro for bluejay: Kali rolling + Phosh + the hybris layer,
# on Lumen's boot chain (DECISIONS 068).
#
# Three stages, each skippable if its artifact already exists:
#
#   1. upstream  -- NetHunter Pro's own debos recipe builds a device-independent
#                   Kali arm64 rootfs tarball (`build.sh -v rootfs -a arm64`).
#                   This is the slow part: a full Kali+Phosh+tools install,
#                   emulated, because the host is amd64 and the target arm64.
#   2. graft     -- rootfs/nethunter/bluejay-hybris.yaml adds the Droidian
#                   snapshot archive, the HAL clients, and Lumen's overlay.
#   3. assemble  -- unpack the grafted tarball into a flashable ext4 rootfs.img
#                   with the Halium 16 GSI beside it.
#
# Stage 3 is rootless (fuse2fs -o fakeroot), like scripts/make-rootfs.sh.
# Stages 1 and 2 run debos in podman and need /dev/kvm.
#
# Usage: scripts/make-nethunter-rootfs.sh <out rootfs.img> [ssh pubkey]
#   STAGE=1|2|3   run a single stage
#   SIZE=10G      rootfs.img size
set -euo pipefail

SIZE=${SIZE:-10G}
WORK=${WORK:-$HOME/lumen-work/nethunter-pro}
UPSTREAM=$WORK/kali-nethunter-pro
UPSTREAM_COMMIT=82b0e381709ae4c5100a729be000560b3bd7a94b
BRANCH=${BRANCH:-kali-rolling}
KALI_TARBALL=$WORK/rootfs-rolling-arm64.tar.xz
GRAFTED=$WORK/nethunter-bluejay-arm64.tar.xz
STAGING=$WORK/staging
# debos/fakemachine takes its working directory from $TMPDIR, which upstream
# wires to SCRATCHPAD_DIR. Unset, it lands in /tmp -- a 7.5G tmpfs on this
# host, i.e. the intermediate rootfs would go to RAM and the build would die.
# (The scratch *disk*, fake-scratch.img.*, is always created in $PWD and
# removed afterwards by upstream's build.sh.)
SCRATCH=${SCRATCH:-$WORK/scratch}
GSI=${GSI:-$HOME/lumen-work/halium/gsi-98/system/var/lib/lxc/android/android-rootfs.img}
IMAGE=${IMAGE:-kali-build/kali-nethunterpro}
# Halium's initrd carries e2fsprogs 1.43.4 and cannot mount newer ext4
# features; same constraint as scripts/make-userdata.sh.
EXT4_OFF='^orphan_file,^metadata_csum_seed,^large_dir'

die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "==== $* ===="; }

# Fedora runs SELinux in enforcing mode and $HOME is labelled user_home_t, which
# a container may not execute from: upstream's build-in-container.sh mounts the
# recipe tree without a :z/:Z label, so build.sh fails with a bare
# "bash: /build/build.sh: Permission denied". Relabelling is allowed without
# root and is idempotent, so do it rather than reimplementing their wrapper
# (which also hands artifacts back with the right ownership).
relabel_for_container() {
    command -v selinuxenabled >/dev/null 2>&1 || return 0
    selinuxenabled 2>/dev/null || return 0
    command -v chcon >/dev/null 2>&1 || return 0
    chcon -Rt container_file_t "$@" 2>/dev/null \
        || echo "warning: could not relabel $* for container access"
}

[[ $# -ge 1 ]] || die "usage: $0 <out rootfs.img> [ssh pubkey]"
out=$1
pubkey=${2:-$HOME/.ssh/id_ed25519.pub}
repo=$(cd "$(dirname "$0")/.." && pwd)
stage=${STAGE:-all}

command -v podman >/dev/null || die "podman is required"
command -v fuse2fs >/dev/null || die "fuse2fs is required (e2fsprogs)"
[[ -w /dev/kvm ]] || die "/dev/kvm is not writable -- debos builds inside a KVM VM"
[[ -f "$pubkey" ]] || die "missing ssh pubkey $pubkey"
podman image exists "$IMAGE" || die "container image $IMAGE missing; build it with:
    cd $UPSTREAM && podman build -t $IMAGE ."

# A Kali rootfs with the NetHunter tooling unpacks to several GB, and debos
# does its work in a scratch disk before packing. Fail now, not an hour in.
need_gb=${NEED_GB:-23}
avail_gb=$(df -BG --output=avail "$WORK" 2>/dev/null | tail -1 | tr -dc '0-9')
if [[ -n "$avail_gb" && "$avail_gb" -lt "$need_gb" ]]; then
    die "only ${avail_gb}G free under $WORK; this build wants ~${need_gb}G.
Reclaimable intermediates (regenerable, see DECISIONS 068):
    ~/lumen-work/userdata/userdata-raw.img      (12G, make-userdata.sh temp)
    ~/lumen-work/userdata/src/rootfs.img        (8G, copy of lumen-rootfs.img)
Keep userdata-sparse.img -- it is the last known-good Lumen fallback.
Override with NEED_GB=<n> if you know better."
fi

mkdir -p "$WORK" "$SCRATCH"

# --------------------------------------------------------------------------
step "stage 1/3  upstream Kali arm64 rootfs"
# --------------------------------------------------------------------------
if [[ "$stage" == "all" || "$stage" == 1 ]]; then
    if [[ -f "$KALI_TARBALL" ]]; then
        echo "exists, skipping: $KALI_TARBALL"
    else
        [[ -d "$UPSTREAM" ]] || die "upstream recipes missing; clone them:
    git clone https://gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-pro.git $UPSTREAM"
        got=$(git -C "$UPSTREAM" rev-parse HEAD)
        [[ "$got" == "$UPSTREAM_COMMIT" ]] || \
            echo "warning: upstream at $got, pinned $UPSTREAM_COMMIT"
        install -D -m644 "$pubkey" "$UPSTREAM/overlays/ssh/authorized_keys"
        relabel_for_container "$UPSTREAM" "$WORK"
        ( cd "$UPSTREAM" && OUT_DIR=$WORK SCRATCHPAD_DIR=$SCRATCH \
            ./build-in-container.sh \
              --branch "$BRANCH" --variant rootfs --arch arm64 --ssh )
        [[ -f "$KALI_TARBALL" ]] || die "stage 1 produced no $KALI_TARBALL
(check $WORK for a differently-named rootfs-*.tar.xz and pass it as KALI_TARBALL)"
    fi
fi

# --------------------------------------------------------------------------
step "stage 2/3  graft the hybris layer"
# --------------------------------------------------------------------------
if [[ "$stage" == "all" || "$stage" == 2 ]]; then
    [[ -f "$KALI_TARBALL" ]] || die "stage 2 needs $KALI_TARBALL (run stage 1)"
    # debos only exposes the recipe's own directory to the build VM, so stage
    # everything the recipe reads into one tree.
    rm -rf "$STAGING"
    mkdir -p "$STAGING"
    cp -a "$repo/rootfs/nethunter/." "$STAGING/"
    cp -a "$repo/rootfs/overlay" "$STAGING/overlay"
    # Hardlink, not copy: the tarball is multiple GB and staging is on the
    # same filesystem. Falls back to a copy across filesystems.
    ln "$KALI_TARBALL" "$STAGING/$(basename "$KALI_TARBALL")" 2>/dev/null \
        || cp -a "$KALI_TARBALL" "$STAGING/$(basename "$KALI_TARBALL")"
    relabel_for_container "$STAGING" "$SCRATCH"
    podman run --rm --device /dev/kvm \
        -v "$STAGING:/rec:z" -v "$SCRATCH:$SCRATCH:z" \
        --env "TMPDIR=$SCRATCH" -w /rec "$IMAGE" \
        debos --verbose \
          -t "rootfs:$(basename "$KALI_TARBALL")" \
          -t "out:$(basename "$GRAFTED")" \
          bluejay-hybris.yaml
    [[ -f "$STAGING/$(basename "$GRAFTED")" ]] || die "stage 2 produced no tarball"
    mv -f "$STAGING/$(basename "$GRAFTED")" "$GRAFTED"
    rm -rf "$STAGING" "${SCRATCH:?}"/* 2>/dev/null || true
    echo "grafted: $GRAFTED ($(du -h "$GRAFTED" | cut -f1))"
fi

# --------------------------------------------------------------------------
step "stage 3/3  assemble rootfs.img"
# --------------------------------------------------------------------------
if [[ "$stage" == "all" || "$stage" == 3 ]]; then
    [[ -f "$GRAFTED" ]] || die "stage 3 needs $GRAFTED (run stage 2)"
    [[ -f "$GSI" ]] || die "missing Halium 16 GSI at $GSI"

    mnt=$(mktemp -d)
    cleanup() {
        mountpoint -q "$mnt" && { fusermount3 -u "$mnt" 2>/dev/null || fusermount -u "$mnt"; }
        rmdir "$mnt" 2>/dev/null || true
    }
    trap cleanup EXIT

    echo "mkfs.ext4 $SIZE (without $EXT4_OFF)"
    rm -f "$out"
    mkfs.ext4 -q -F -L nethunter -O "$EXT4_OFF" "$out" "$SIZE"
    fuse2fs "$out" "$mnt" -o fakeroot >/dev/null 2>&1

    echo "unpack $(basename "$GRAFTED")"
    tar --same-owner -xpJf "$GRAFTED" -C "$mnt"

    echo "Halium 16 GSI"
    install -D -o 0 -g 0 -m 644 "$GSI" "$mnt/var/lib/lxc/android/android-rootfs.img"
    [[ "$(sha256sum "$mnt/var/lib/lxc/android/android-rootfs.img" | cut -d' ' -f1)" \
       == "$(sha256sum "$GSI" | cut -d' ' -f1)" ]] || die "GSI copy mismatch"

    # Modules Android's loader skips but our kernel needs (rootfs/README.md).
    kver=$(find "$mnt/lib/modules" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null | head -1 || true)
    if [[ -n "$kver" ]]; then echo "modules dir present: $kver"; else
        echo "note: no /lib/modules in the image -- stock modules come from the"
        echo "      device's vendor_dlkm via lumen-android-prepare"
    fi

    sync
    cleanup; trap - EXIT
    e2fsck -fn "$out" >/dev/null 2>&1 || die "filesystem check failed on $out"
    echo
    echo "built $out ($(du -h "$out" | cut -f1) used of $SIZE)"
    echo "sha256 $(sha256sum "$out" | cut -d' ' -f1)"
    echo
    echo "next: scripts/make-userdata.sh $out <out userdata-sparse.img>"
    echo "      (bump its SIZE if this rootfs no longer fits a 12G userdata)"
fi
