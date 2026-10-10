#!/usr/bin/env bash
# Print the Pixel 6a's identity and lock/boot state. Read-only: it only queries
# properties (adb) or variables (fastboot) and never writes to the device.
#
# Usage: scripts/device-info.sh        (phone booted with USB debugging on,
#                                       or sitting in the bootloader)
set -euo pipefail

EXPECTED_DEVICE="bluejay"

die() { echo "error: $*" >&2; exit 1; }

command -v adb >/dev/null || die "adb not found (sudo dnf install android-tools)"
command -v fastboot >/dev/null || die "fastboot not found (sudo dnf install android-tools)"

adb_count=$(adb devices | awk 'NR > 1 && $2 == "device"' | wc -l)
fastboot_count=$(fastboot devices | wc -l)

if (( adb_count + fastboot_count == 0 )); then
    die "no device found. Plug it in and allow USB debugging, or boot to the bootloader."
fi
if (( adb_count + fastboot_count > 1 )); then
    die "more than one device connected; unplug the others"
fi

if (( adb_count == 1 )); then
    prop() { adb shell getprop "$1" | tr -d '\r'; }
    device=$(prop ro.product.device)
    echo "mode:               android (adb)"
    echo "device:             $device"
    echo "model:              $(prop ro.product.model)"
    echo "android version:    $(prop ro.build.version.release)"
    echo "build id:           $(prop ro.build.id)"
    echo "security patch:     $(prop ro.build.version.security_patch)"
    echo "bootloader:         $(prop ro.bootloader)"
    echo "baseband:           $(prop gsm.version.baseband)"
    echo "slot:               $(prop ro.boot.slot_suffix)"
    echo "flash locked:       $(prop ro.boot.flash.locked)   (1 = locked)"
    echo "verified boot:      $(prop ro.boot.verifiedbootstate)   (green = stock + locked)"
    # Android 17 no longer exposes the OEM-unlocking toggle as a property; the
    # bootloader reports it (fastboot mode: "unlock ability").
    if adb shell 'command -v su' >/dev/null 2>&1; then
        echo "root (su):          available"
    else
        echo "root (su):          not available"
    fi
else
    var() { fastboot getvar "$1" 2>&1 | awk -F': ' -v k="$1" '$1 == k { print $2; exit }'; }
    device=$(var product)
    echo "mode:               bootloader (fastboot)"
    echo "device:             $device"
    echo "bootloader:         $(var version-bootloader)"
    echo "baseband:           $(var version-baseband)"
    echo "current slot:       $(var current-slot)"
    echo "unlocked:           $(var unlocked)"
    ability=$(fastboot flashing get_unlock_ability 2>&1 | awk -F': ' '/get_unlock_ability/ { print $2; exit }')
    echo "unlock ability:     ${ability:-?}   (1 = OEM unlocking allowed)"
    echo "secure:             $(var secure)"
fi

if [[ "$device" != "$EXPECTED_DEVICE" ]]; then
    echo
    echo "WARNING: this is '$device', not '$EXPECTED_DEVICE' (Pixel 6a). Lumen scripts will refuse to touch it."
    exit 2
fi
