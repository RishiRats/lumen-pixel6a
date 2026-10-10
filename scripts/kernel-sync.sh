#!/usr/bin/env bash
# Fetch the Pixel 6a kernel source (Kleaf tree) into the fast disk and pin it.
# Runs inside the build container (scripts/build-shell.sh scripts/kernel-sync.sh)
# or calls into it automatically.
#
# Shallow (--depth=1, current branch only) to fit on the laptop NVMe. The exact
# revisions synced are written to kernel/manifest-pinned.xml in this repo, so a
# later sync can reproduce the same tree with: KERNEL_MANIFEST=pinned.
#
# Usage: scripts/kernel-sync.sh
set -euo pipefail

BRANCH="android-gs-bluejay-6.1-android16"   # matches the 6a's Android 16 6.1 kernel
MANIFEST_URL="https://android.googlesource.com/kernel/manifest"
TREE="/work/kernel-bluejay"
PINNED="/lumen/kernel/manifest-pinned.xml"

# Re-exec inside the container when run from the host.
if [[ ! -d /work || ! -d /lumen ]]; then
    exec "$(dirname "$0")/build-shell.sh" /lumen/scripts/kernel-sync.sh "$@"
fi

git config --global user.name >/dev/null || git config --global user.name "Lumen builder"
git config --global user.email >/dev/null || git config --global user.email "builder@localhost"
git config --global color.ui false

mkdir -p "$TREE"
cd "$TREE"
if [[ "${KERNEL_MANIFEST:-}" == "pinned" ]]; then
    [[ -f "$PINNED" ]] || { echo "error: no $PINNED yet" >&2; exit 1; }
    repo init -u "$MANIFEST_URL" -b "$BRANCH" --depth=1 --no-clone-bundle
    cp "$PINNED" .repo/manifests/pinned.xml
    repo init -m pinned.xml
else
    repo init -u "$MANIFEST_URL" -b "$BRANCH" --depth=1 --no-clone-bundle
fi

# Our overrides (e.g. aosp/ pinned to the GKI release the phone runs).
mkdir -p .repo/local_manifests
cp /lumen/kernel/local_manifests/*.xml .repo/local_manifests/

repo sync -c --no-tags --no-clone-bundle --optimized-fetch -j"$(nproc)"

# Record exactly what we got. /lumen is read-only in the container, so print it
# to /work and let the host copy it into the repo.
repo manifest -r -o /work/kernel-manifest-pinned.xml
echo
echo "Synced $BRANCH into $TREE ($(du -sh "$TREE" | cut -f1))."
echo "Pinned manifest: /work/kernel-manifest-pinned.xml (copy to kernel/manifest-pinned.xml)"
