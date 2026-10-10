#!/usr/bin/env bash
# Make our kernel's boot.img safe to boot on the phone: copy the stock boot.img's
# AVB footer properties (security patch, OS version) onto it.
#
# Why: Kleaf stamps GKI boot.img with its own security_patch (2027-03-05 at our
# tag). The bootloader passes that to KeyMint, which upgrades the disk
# encryption keys to the newer patch level, irreversibly. The next stock boot
# (2026-04-05) is then a "downgrade", userdata can't be unlocked, and Android
# lands in recovery ("Cannot load Android system"). This happened 2026-10-10;
# only a factory reset recovered it. Matching stock's values avoids it.
#
# Usage: scripts/kernel-bootimg.sh <our boot.img> <stock boot.img> <out.img>
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
[[ $# -eq 3 ]] || die "usage: $0 <our boot.img> <stock boot.img> <out.img>"
ours=$1 stock=$2 out=$3
avbtool=${AVBTOOL:-$HOME/lumen-work/kernel-bluejay/prebuilts/kernel-build-tools/linux-x86/bin/avbtool}
[[ -x "$avbtool" ]] || die "avbtool not found (set AVBTOOL)"

info=$("$avbtool" info_image --image "$stock")
prop() { sed -n "s/^ *Prop: $1 -> '\(.*\)'$/\1/p" <<<"$info"; }
patch=$(prop com.android.build.boot.security_patch)
osver=$(prop com.android.build.boot.os_version)
size=$(sed -n 's/^Image size: *\([0-9]*\) bytes$/\1/p' <<<"$info")
[[ -n "$patch" && -n "$osver" && -n "$size" ]] || die "couldn't read stock boot.img footer"

cp "$ours" "$out"
# Kleaf's boot.img has a footer, a freshly packed one doesn't.
if "$avbtool" info_image --image "$out" >/dev/null 2>&1; then
    "$avbtool" erase_footer --image "$out"
fi
# Unlocked bootloader: the footer only carries properties, so no signing key
# (algorithm NONE, like stock's footer descriptor).
"$avbtool" add_hash_footer --image "$out" \
    --partition_name boot --partition_size "$size" \
    --prop "com.android.build.boot.security_patch:$patch" \
    --prop "com.android.build.boot.os_version:$osver"

got=$("$avbtool" info_image --image "$out" | sed -n "s/^ *Prop: com.android.build.boot.security_patch -> '\(.*\)'$/\1/p")
[[ "$got" == "$patch" ]] || die "footer check failed ($got != $patch)"
echo "$out: security_patch $patch, os_version $osver (matches stock)"
