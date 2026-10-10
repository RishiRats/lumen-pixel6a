#!/usr/bin/env bash
# Build the bluejay kernel (GKI from source) with a Lumen defconfig fragment.
# Runs inside the build container (re-execs itself there from the host).
#
# Usage: scripts/kernel-build.sh [fragment]   default: lumen_test_defconfig
#   Fragments live in kernel/ and are copied into the tree as //lumen.
#   Output: /work/kernel-bluejay/out/bluejay/dist/ (boot.img = kernel only)
set -euo pipefail

FRAGMENT=${1:-lumen_test_defconfig}
TREE=/work/kernel-bluejay

if [[ ! -d /work || ! -d /lumen ]]; then
    exec "$(dirname "$0")/build-shell.sh" /lumen/scripts/kernel-build.sh "$@"
fi

[[ -f "/lumen/kernel/$FRAGMENT" ]] || { echo "error: no kernel/$FRAGMENT" >&2; exit 1; }
rm -rf "$TREE/lumen"
mkdir -p "$TREE/lumen"
cp /lumen/kernel/BUILD.bazel /lumen/kernel/*_defconfig "$TREE/lumen/"

cd "$TREE"
# use_source_tree_aosp: build GKI from source (needed for config changes).
# notrim: keep all exports, so the phone's stock modules find every symbol.
# jobs=8 / thin LTO: fits the laptop's 14 GB RAM.
./build_bluejay.sh \
    --config=use_source_tree_aosp \
    --defconfig_fragment="//lumen:$FRAGMENT" \
    --lto=thin --notrim --jobs=8
