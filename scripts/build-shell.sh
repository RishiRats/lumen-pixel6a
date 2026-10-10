#!/usr/bin/env bash
# Open a shell (or run a command) in the Lumen build container.
#
# Storage is split by speed (the external disk is a USB 2 HDD, ~30 MB/s):
#   /work  LUMEN_FAST  laptop NVMe: the tree being built, build output, ccache
#   /bulk  LUMEN_BULK  external disk: factory images, repo mirrors, downloads,
#                      archived builds, backup copies
# Both must be Linux filesystems (ext4/btrfs/xfs): NTFS breaks AOSP builds.
#
# Usage: scripts/build-shell.sh [command...]
#   LUMEN_FAST  default ~/lumen-work
#   LUMEN_BULK  default /mnt/lumen (optional: skipped with a warning if absent)
set -euo pipefail

IMAGE="lumen-build"
FAST=${LUMEN_FAST:-$HOME/lumen-work}
BULK=${LUMEN_BULK:-/mnt/lumen}
MIN_FAST_GB=10   # warn below this: a kernel build alone needs ~20 GB
repo_root=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "error: $*" >&2; exit 1; }

check_fs() {
    local fstype
    fstype=$(stat -f -c %T "$1")
    case "$fstype" in
        ext2/ext3|btrfs|xfs) ;;
        *) die "$1 is on '$fstype'; use ext4, btrfs or xfs" ;;
    esac
}

mkdir -p "$FAST"
check_fs "$FAST"
free_gb=$(df -BG --output=avail "$FAST" | tail -n1 | tr -dc '0-9')
if (( free_gb < MIN_FAST_GB )); then
    echo "warning: only ${free_gb} GB free on the fast disk ($FAST)" >&2
fi

mounts=(-v "$FAST:/work" -v "$repo_root:/lumen:ro")
if findmnt -n "$BULK" >/dev/null 2>&1 || [[ -d "$BULK" && "$BULK" != /mnt/lumen ]]; then
    check_fs "$BULK"
    mounts+=(-v "$BULK:/bulk")
else
    echo "warning: bulk disk $BULK not mounted; /bulk won't exist in the container" >&2
fi

if ! podman image exists "$IMAGE"; then
    echo "Building the $IMAGE image (first run only)..."
    podman build -t "$IMAGE" "$repo_root/container"
fi

# A terminal only when there is one (lets scripts run commands non-interactively).
tty_flags=(-i)
[[ -t 0 && -t 1 ]] && tty_flags=(-it)

# keep-id: files created in /work and /bulk belong to you on the host.
# label=disable: no SELinux confinement for this container instead of :z
# relabelling, which walks every file of multi-million-file source trees on
# each start (and fails on root-owned dirs like lost+found).
exec podman run --rm "${tty_flags[@]}" \
    --userns=keep-id \
    --security-opt label=disable \
    "${mounts[@]}" \
    -e CCACHE_DIR=/work/.ccache \
    "$IMAGE" "$@"
