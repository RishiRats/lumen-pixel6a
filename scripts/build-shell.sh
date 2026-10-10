#!/usr/bin/env bash
# Open a shell in the Lumen build container with the work directory mounted.
#
# Usage: LUMEN_WORK=/mnt/lumen-ssd scripts/build-shell.sh [command...]
#   LUMEN_WORK  where sources and build output live (needs ~150+ GB for Halium).
#               Must be a Linux filesystem (ext4/btrfs): NTFS breaks AOSP builds.
set -euo pipefail

IMAGE="lumen-build"
repo_root=$(cd "$(dirname "$0")/.." && pwd)

die() { echo "error: $*" >&2; exit 1; }

[[ -n "${LUMEN_WORK:-}" ]] || die "set LUMEN_WORK to the build directory on the SSD (see docs/BRINGUP.md)"
[[ -d "$LUMEN_WORK" ]] || die "LUMEN_WORK=$LUMEN_WORK does not exist"
fstype=$(stat -f -c %T "$LUMEN_WORK")
case "$fstype" in
    ext2/ext3|btrfs|xfs) ;;
    *) die "LUMEN_WORK is on '$fstype'; use ext4, btrfs or xfs" ;;
esac

if ! podman image exists "$IMAGE"; then
    echo "Building the $IMAGE image (first run only)..."
    podman build -t "$IMAGE" "$repo_root/container"
fi

# keep-id: files created in /work belong to you on the host.
# :z relabels for SELinux (Fedora enforces it).
exec podman run --rm -it \
    --userns=keep-id \
    -v "$LUMEN_WORK:/work:z" \
    -v "$repo_root:/lumen:ro,z" \
    -e CCACHE_DIR=/work/.ccache \
    "$IMAGE" "$@"
