#!/usr/bin/env bash
# Build Lumen's bluejay kernel and pack a boot.img that is safe to `fastboot boot`.
#
# Kernel-only (GKI from source, //aosp:kernel_aarch64) with a Lumen defconfig
# fragment. The phone keeps its own stock vendor_boot/vendor_dlkm modules
# (DECISIONS 016), so we don't rebuild them. Approach follows LuneOS's
# luneos-bootimg-bluejay.
#
# Usage: scripts/kernel-build.sh [fragment]   default: lumen_defconfig
#   Output: ~/lumen-work/out/<fragment>/boot.img   (stamped with stock's patch
#           level via kernel-bootimg.sh: see kernel/README.md for why)
set -euo pipefail

FRAGMENT=${1:-lumen_defconfig}
TREE=/work/kernel-bluejay
# Modules the fragment makes built-in. Kleaf's curated GKI module list fails
# the build if a listed .ko is no longer produced (from LuneOS).
BUILTIN_NOW=(
    drivers/net/ppp/bsd_comp.ko drivers/net/ppp/ppp_deflate.ko
    drivers/net/ppp/ppp_generic.ko drivers/net/ppp/pppox.ko
    drivers/net/slip/slhc.ko net/l2tp/l2tp_core.ko
)

# ---- host side: run the build in the container, then pack and stamp ----
if [[ ! -d /work || ! -d /lumen ]]; then
    here=$(cd "$(dirname "$0")" && pwd)
    "$here/build-shell.sh" /lumen/scripts/kernel-build.sh "$FRAGMENT"
    out="$HOME/lumen-work/out/$FRAGMENT"
    "$here/kernel-bootimg.sh" "$out/boot-unstamped.img" \
        "$HOME/lumen-work/factory/stock-img/boot.img" "$out/boot.img"
    echo "ready: $out/boot.img"
    exit 0
fi

# ---- container side ----
[[ -f "/lumen/kernel/$FRAGMENT" ]] || { echo "error: no kernel/$FRAGMENT" >&2; exit 1; }
rm -rf "$TREE/lumen"
mkdir -p "$TREE/lumen"
cp /lumen/kernel/BUILD.bazel /lumen/kernel/*_defconfig "$TREE/lumen/"

cd "$TREE"
if [[ "$FRAGMENT" == lumen_defconfig ]]; then
    for ko in "${BUILTIN_NOW[@]}"; do
        sed -i "\\#\"$ko\",#d" aosp/modules.bzl
    done
fi

# notrim: keep every export, so stock modules always find their symbols.
# jobs=8 / thin LTO: fits the laptop's 14 GB RAM.
tools/bazel build \
    --config=use_source_tree_aosp \
    --defconfig_fragment="//lumen:$FRAGMENT" \
    --lto=thin --notrim --jobs=8 \
    //aosp:kernel_aarch64

out="/work/out/$FRAGMENT"
mkdir -p "$out"
cp -f bazel-bin/aosp/kernel_aarch64/Image.lz4 bazel-bin/aosp/kernel_aarch64/Module.symvers "$out/"
chmod u+w "$out"/*
# Same layout as stock: boot image header v4, kernel only (the ramdisk and
# modules come from vendor_boot).
python3 tools/mkbootimg/mkbootimg.py --header_version 4 \
    --kernel "$out/Image.lz4" --output "$out/boot-unstamped.img"
