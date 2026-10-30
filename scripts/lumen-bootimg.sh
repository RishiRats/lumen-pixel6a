#!/usr/bin/env bash
# Pack a flashable Lumen boot image: our kernel + Lumen's ramdisk + our cmdline,
# with stock's AVB footer properties.
#
# scripts/kernel-build.sh produces a KERNEL-ONLY boot.img, which is what
# `fastboot boot` wants for a quick test. The image that lives in boot_a is a
# different thing: it carries Lumen's own ramdisk (scripts/make-initrd.sh), so
# the phone boots Debian instead of Android. Up to now that image was packed by
# hand each time; this script is that sequence, so a new kernel can be flashed
# without reconstructing it from shell history.
#
# Usage: scripts/lumen-bootimg.sh [out.img]
#   LUMEN_KERNEL   kernel image    default ~/lumen-work/out/lumen_defconfig/Image.lz4
#   LUMEN_RAMDISK  ramdisk         default ~/lumen-work/out/lumen-boot/initrd-tipcfirst.img
#   LUMEN_CMDLINE  kernel cmdline  default "loglevel=7 printk.devkmsg=on"
#                                  (what boot_a carries today -- read back with
#                                   tools/mkbootimg/unpack_bootimg.py)
#
# It does not flash. It prints the command to flash, which stays a decision the
# owner makes per CLAUDE.md rule 1.
set -euo pipefail

FAST=${LUMEN_FAST:-$HOME/lumen-work}
TREE=${LUMEN_KERNEL_TREE:-$FAST/kernel-bluejay}
KERNEL=${LUMEN_KERNEL:-$FAST/out/lumen_defconfig/Image.lz4}
RAMDISK=${LUMEN_RAMDISK:-$FAST/out/lumen-boot/initrd-tipcfirst.img}
CMDLINE=${LUMEN_CMDLINE:-"loglevel=7 printk.devkmsg=on"}
STOCK=${LUMEN_STOCK_BOOT:-$FAST/factory/stock-img/boot.img}
OUT=${1:-$FAST/out/lumen-boot/boot-lumen-$(date +%Y%m%d-%H%M).img}

here=$(cd "$(dirname "$0")" && pwd)
die() { echo "error: $*" >&2; exit 1; }

for f in "$KERNEL" "$RAMDISK" "$STOCK" "$TREE/tools/mkbootimg/mkbootimg.py"; do
    [[ -r "$f" ]] || die "missing $f"
done
mkdir -p "$(dirname "$OUT")"

# Header v4 and kernel+ramdisk only, the same shape as the image currently in
# boot_a. No vendor_boot is built: the phone keeps its stock one, which is where
# the modules and the first-stage init come from (DECISIONS 016, 020).
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Plain python3, not -I: mkbootimg.py imports its sibling gki/ package, which
# an isolated interpreter cannot see (it drops the script's own directory).
python3 "$TREE/tools/mkbootimg/mkbootimg.py" \
    --header_version 4 \
    --kernel "$KERNEL" \
    --ramdisk "$RAMDISK" \
    --cmdline "$CMDLINE" \
    --output "$tmp/unstamped.img"

# Never skip this: an unstamped image lets KeyMint upgrade the disk encryption
# keys to Kleaf's newer patch level, and the next stock boot cannot unlock
# userdata (kernel/README.md).
"$here/kernel-bootimg.sh" "$tmp/unstamped.img" "$STOCK" "$OUT"

echo
echo "kernel:  $KERNEL"
echo "ramdisk: $RAMDISK"
echo "cmdline: $CMDLINE"
echo "image:   $OUT"
echo
echo "To test without flashing (preferred, CLAUDE.md rule 5):"
echo "    fastboot boot $OUT"
echo "To install it as the boot slot the phone starts from (needs confirmation):"
echo "    fastboot flash boot $OUT"
