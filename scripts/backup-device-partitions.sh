#!/usr/bin/env bash
# Back up the Pixel 6a's partitions to the build host BEFORE any flashing
# (CLAUDE.md device-safety rules 3 and 4, ROADMAP Stage 1).
#
# The device-unique ones (efs*, persist, modem_userdata, devinfo, ...) hold the
# IMEI and radio calibration and cannot be downloaded again. Rather than trust a
# hand-written name list, this dumps every partition except the large ones that
# the factory image can always restore (super, userdata), so nothing unique is
# missed.
#
# Read-only on the device: it only runs `dd` reads and `sha256sum`. Needs root
# (Magisk `su`), because these partitions aren't readable otherwise.
#
# Usage: scripts/backup-device-partitions.sh [output-dir]
#   default output: ~/lumen-backups/<serial>-<timestamp>
#   The backup contains device identifiers (IMEI): keep it private and never
#   commit it. Copy it to a second disk afterwards.
set -euo pipefail

EXPECTED_DEVICE="bluejay"
SKIP_PARTITIONS=(userdata super)          # restorable from a factory image, and huge
MAX_BYTES=$(( 1024 * 1024 * 1024 ))       # skip anything bigger than 1 GiB as well

die() { echo "error: $*" >&2; exit 1; }
# Run a command as root on the device. Arguments are passed through `su -c`.
dsu() { adb shell "su -c '$*'" | tr -d '\r'; }

command -v adb >/dev/null || die "adb not found (sudo dnf install android-tools)"
command -v sha256sum >/dev/null || die "sha256sum not found"

[[ $(adb devices | awk 'NR > 1 && $2 == "device"' | wc -l) -eq 1 ]] \
    || die "need exactly one device booted into Android with USB debugging on"

device=$(adb shell getprop ro.product.device | tr -d '\r')
[[ "$device" == "$EXPECTED_DEVICE" ]] || die "this is '$device', not '$EXPECTED_DEVICE'; refusing"

[[ $(dsu id 2>/dev/null) == *"uid=0"* ]] \
    || die "no root. Approve the Magisk superuser prompt on the phone (see docs/BRINGUP.md)"

serial=$(adb get-serialno | tr -d '\r')
out=${1:-"$HOME/lumen-backups/${serial}-$(date +%Y%m%d-%H%M%S)"}
[[ -e "$out" ]] && die "$out already exists; refusing to overwrite a backup"
mkdir -p "$out"
chmod 700 "$out"

echo "Backing up $device ($serial) to $out"

# Device info alongside the images, for later reference.
{
    for p in ro.product.device ro.build.fingerprint ro.bootloader gsm.version.baseband ro.boot.slot_suffix; do
        echo "$p=$(adb shell getprop "$p" | tr -d '\r')"
    done
} > "$out/device.txt"

mapfile -t names < <(dsu ls /dev/block/by-name | tr -s ' \t' '\n' | sed '/^$/d' | sort)
(( ${#names[@]} > 0 )) || die "could not list /dev/block/by-name"

: > "$out/SHA256SUMS"
: > "$out/skipped.txt"
for name in "${names[@]}"; do
    if [[ " ${SKIP_PARTITIONS[*]} " == *" $name "* ]]; then
        echo "$name: skipped (restorable from factory image)" >> "$out/skipped.txt"
        continue
    fi
    dev=$(dsu readlink -f "/dev/block/by-name/$name")
    bytes=$(dsu blockdev --getsize64 "$dev")
    if [[ ! "$bytes" =~ ^[0-9]+$ ]]; then
        echo "$name: skipped (could not read size: $bytes)" >> "$out/skipped.txt"
        continue
    fi
    if (( bytes > MAX_BYTES )); then
        echo "$name: skipped ($bytes bytes > 1 GiB)" >> "$out/skipped.txt"
        continue
    fi

    printf '  %-24s %10d bytes ... ' "$name" "$bytes"
    adb exec-out "su -c 'dd if=$dev bs=1M 2>/dev/null'" > "$out/$name.img"

    # Verify: hash on the device must match hash of what arrived.
    remote=$(dsu sha256sum "$dev" | awk '{print $1}')
    local_hash=$(sha256sum "$out/$name.img" | awk '{print $1}')
    local_bytes=$(stat -c %s "$out/$name.img")
    if [[ "$remote" != "$local_hash" || "$local_bytes" != "$bytes" ]]; then
        echo "MISMATCH"
        die "$name: copy doesn't match the device (size $local_bytes/$bytes). Re-run the backup."
    fi
    echo "$local_hash  $name.img" >> "$out/SHA256SUMS"
    echo "ok"
done

echo
echo "Done: $(wc -l < "$out/SHA256SUMS") partitions verified in $out"
echo "Skipped: see $out/skipped.txt"
echo "Next: copy $out to a second disk (e.g. the build SSD) before flashing anything."
