#!/usr/bin/env bash
# Build a flashable vendor_dlkm.img for our kernel: Google's stock image with
# our modules swapped in.
#
# Why: on the 6a, vendor_dlkm holds both the Tensor drivers and the GKI modules
# (cfg80211, bluetooth, ...). GKI enforces CONFIG_MODULE_SIG_PROTECT, so a
# self-built kernel rejects Google-signed modules: Wi-Fi/BT/NFC never load and
# Android's Rescue Party ends in recovery. Our modules are signed with our
# kernel's key. Kleaf's own vendor_dlkm.img keeps modules in a versioned subdir
# (/lib/modules/<ver>/), but Android loads from a flat /lib/modules/; Google's
# platform build does that flattening, so we do it here.
#
# Starting from the stock image keeps everything else identical: etc/
# (build.prop, init.insmod.bluejay.cfg), directory layout and SELinux labels.
# The stock AVB footer is removed, so flash vbmeta with
# --disable-verity --disable-verification alongside it.
#
# Usage: scripts/make-vendor-dlkm.sh <stock vendor_dlkm.img> <our kleaf vendor_dlkm.img> <out.img>
set -euo pipefail

KO_LABEL="u:object_r:vendor_kernel_modules:s0"
FILE_LABEL="u:object_r:vendor_file:s0"
MOD_PREFIX="/vendor/lib/modules"     # path format stock modules.dep uses
GROW_MB=24                           # headroom: our modules may be larger

die() { echo "error: $*" >&2; exit 1; }
[[ $# -eq 3 ]] || die "usage: $0 <stock vendor_dlkm.img> <our vendor_dlkm.img> <out.img>"
stock=$1 ours=$2 out=$3
avbtool="$(dirname "$0")/../../lumen-work/kernel-bluejay/prebuilts/kernel-build-tools/linux-x86/bin/avbtool"
avbtool=${AVBTOOL:-$avbtool}
for t in debugfs resize2fs e2fsck "$avbtool"; do command -v "$t" >/dev/null || [[ -x "$t" ]] || die "missing tool: $t"; done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 1. Pull our modules and metadata out of the Kleaf image (versioned dir).
verdir=$(debugfs -R "ls /lib/modules" "$ours" 2>/dev/null | tr -s ' ' '\n' | grep -E '^[0-9]+\.[0-9]+' | head -n1)
[[ -n "$verdir" ]] || die "no /lib/modules/<version> in $ours"
mkdir -p "$work/ours"
debugfs -R "rdump /lib/modules/$verdir $work/ours" "$ours" 2>/dev/null
src="$work/ours/$verdir"
mapfile -t our_kos < <(find "$src" -name '*.ko' -printf '%f\n' | sort)
mapfile -t stock_kos < <(debugfs -R "ls /lib/modules" "$stock" 2>/dev/null | tr -s ' ' '\n' | grep '\.ko$' | sort)
echo "modules: ours ${#our_kos[@]}, stock ${#stock_kos[@]}"
only_stock=$(comm -23 <(printf '%s\n' "${stock_kos[@]}") <(printf '%s\n' "${our_kos[@]}"))
only_ours=$(comm -13 <(printf '%s\n' "${stock_kos[@]}") <(printf '%s\n' "${our_kos[@]}"))
[[ -z "$only_stock" ]] || echo "  only in stock (will be removed): $only_stock" | tr '\n' ' '
[[ -z "$only_ours" ]] || echo "  only in ours (will be added): $only_ours" | tr '\n' ' '
echo

# 2. Flat metadata in stock's format.
meta="$work/meta"
mkdir -p "$meta"
sed -E "s#[^:[:space:]]*/([^/:[:space:]]+\.ko)#${MOD_PREFIX}/\1#g" "$src/modules.dep" > "$meta/modules.dep"
for f in modules.alias modules.softdep; do
    [[ -f "$src/$f" ]] && cp "$src/$f" "$meta/$f"
done
load=$(find "$src" -name 'modules.load' | head -n1)
[[ -n "$load" ]] || die "no modules.load in our image"
sed 's#.*/##' "$load" > "$meta/modules.load"
blk=$(find "$src" -name 'modules.blocklist' | head -n1)
if [[ -n "$blk" ]]; then cp "$blk" "$meta/modules.blocklist"; fi

# 3. Copy stock image, drop its AVB footer, grow it.
cp "$stock" "$out"
"$avbtool" erase_footer --image "$out"
size_mb=$(( $(stat -c %s "$out") / 1048576 + GROW_MB ))
e2fsck -fy "$out" >/dev/null || true
resize2fs "$out" "${size_mb}M" >/dev/null

# 4. Swap files in with debugfs, restoring owner, mode and SELinux label.
printf '%s\0' "$KO_LABEL" > "$work/ko.label"
printf '%s\0' "$FILE_LABEL" > "$work/file.label"
cmds="$work/debugfs.cmds"
{
    for ko in "${stock_kos[@]}"; do echo "rm /lib/modules/$ko"; done
    for f in modules.dep modules.alias modules.softdep modules.load modules.blocklist; do
        echo "rm /lib/modules/$f"
    done
    for ko in "${our_kos[@]}"; do
        path=$(find "$src" -name "$ko" | head -n1)
        echo "write $path /lib/modules/$ko"
        echo "set_inode_field /lib/modules/$ko mode 0100644"
        echo "set_inode_field /lib/modules/$ko uid 0"
        echo "set_inode_field /lib/modules/$ko gid 0"
        echo "ea_set -f $work/ko.label /lib/modules/$ko security.selinux"
    done
    for f in "$meta"/*; do
        name=$(basename "$f")
        echo "write $f /lib/modules/$name"
        echo "set_inode_field /lib/modules/$name mode 0100644"
        echo "set_inode_field /lib/modules/$name uid 0"
        echo "set_inode_field /lib/modules/$name gid 0"
        echo "ea_set -f $work/file.label /lib/modules/$name security.selinux"
    done
} > "$cmds"
debugfs -w -f "$cmds" "$out" >/dev/null 2>"$work/debugfs.err" || true
if grep -vE '^debugfs [0-9]' "$work/debugfs.err" | grep -q .; then
    grep -vE '^debugfs [0-9]' "$work/debugfs.err" | head -5 >&2
    die "debugfs reported errors"
fi
# debugfs doesn't update the free-block summaries; let e2fsck fix those
# (exit 1 = "errors corrected"), then require a clean read-only check.
e2fsck -fy "$out" >/dev/null || [[ $? -eq 1 ]] || die "e2fsck couldn't repair $out"
e2fsck -fn "$out" >/dev/null || die "filesystem check failed on $out"

# 5. Verify a sample.
n=$(debugfs -R "ls /lib/modules" "$out" 2>/dev/null | tr -s ' ' '\n' | grep -c '\.ko$')
label=$(debugfs -R "ea_get /lib/modules/cfg80211.ko security.selinux" "$out" 2>/dev/null)
echo "built $out: $n modules, cfg80211 label: ${label#*= }"
