#!/usr/bin/env bash
# Boot the Pixel 6a's modem (the CP) and serve it, from Linux.
#
# Takes modem_state from OFFLINE to ONLINE. Run ON THE PHONE as root, with the
# Android container already up (lumen-android.service + lumen-android-prepare),
# because cbd and rfsd are vendor binaries that need libhybris and Android's
# properties. DECISIONS 055.
#
# What took so long to find (DECISIONS 043, 054, 055):
#  - Nothing boots the CP: no init service for cbd exists anywhere on the device,
#    not in /vendor, not in stock's system/system_ext/product, not in any apex.
#    The invocation below was reconstructed from cbd's own getopt string, the
#    Exynos 990 init.baseband.rc of devices with the same modem family, and
#    LineageOS's cpboot_v3 source.
#  - The modem type must be `s5100sit`, NOT `s5100`. Both are accepted, but
#    plain s5100 selects a path that wants /mnt/vendor/efs/nv_5g_data.bin and
#    leaves the protected NV path null, so it dies in prepare_boot_args with
#    "ERR! NV((null)) open fail (Bad address)". `s5100sit` is the SIT variant:
#    8 stages instead of 7, and the nv_normal.bin + nv_protected.bin pair this
#    phone actually has. `s5300` is rejected outright ("Unknown modem").
#  - -P wants a path under /dev/block, and Droidian has no /dev/block/by-name.
#    udev does provide /dev/disk/by-partlabel, so the links are made from that.
#
# SAFETY: EFS is remounted READ-ONLY for the duration. cbd reads nv_normal.bin
# and nv_protected.bin, and when a file it wants is missing it CREATES it -- a
# plain `cbd` with no -t wrote a fresh /mnt/vendor/efs/nv_5g_data.bin. Those
# files carry the radio calibration, so CLAUDE.md rule 3 applies: never let the
# modem stack write them. The omarchy-mobile Tensor port adopts the same rule.
# Back the partitions up before the first run; see docs/DECISIONS.md 055.
set -euo pipefail

SLOT=${LUMEN_SLOT:-a}
die() { echo "error: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root"
[[ -e /dev/umts_boot0 ]] || die "no /dev/umts_boot0: is the cpif driver loaded?"
[[ -x /vendor/bin/cbd ]] || die "/vendor/bin/cbd not found: is /vendor mounted?"

# 1. by-name links, which cbd's -P needs
mkdir -p /dev/block/by-name
for l in /dev/disk/by-partlabel/*; do
	n=$(basename "$l"); t=$(readlink -f "$l")
	case "$n" in
		*_"$SLOT") ln -sf "$t" "/dev/block/by-name/${n%_$SLOT}" ;;
		*_a|*_b)   : ;;
		*)         ln -sf "$t" "/dev/block/by-name/$n" ;;
	esac
done
[[ -e /dev/block/by-name/modem ]] || die "no by-name/modem link"

# 2. keep the NV safe from the modem stack
mount -o remount,ro /mnt/vendor/efs 2>/dev/null || echo "note: could not remount efs ro"

# 3. boot the CP. Not -d: with -d cbd forks and the exit status tells us nothing.
echo "booting the CP..."
/vendor/bin/cbd -t s5100sit -P by-name/modem -bs -me \
	-B umts_boot0 -D umts_dm0 || die "cbd failed (see logcat -s cbd)"

for _ in $(seq 1 20); do
	[[ "$(cat /sys/devices/platform/cpif/modem_state)" == ONLINE ]] && break
	sleep 1
done
state=$(cat /sys/devices/platform/cpif/modem_state)
echo "modem_state: $state"
[[ "$state" == ONLINE ]] || die "CP did not come online"

# 4. serve the modem's remote-filesystem requests. Without this the kernel logs
#    "umts_rfs0 ... rx_demux fail (err -19)" because nothing holds the channel.
if ! pgrep -x rfsd >/dev/null; then
	setsid /vendor/bin/rfsd >/var/log/lumen-rfsd.log 2>&1 &
	sleep 3
fi
pgrep -x rfsd >/dev/null && echo "rfsd running" || echo "WARNING: rfsd did not start"

echo
echo "The CP is up. Calls/SMS/data still need a client that speaks SIT:"
echo "  rild_exynos exits because vendor.samsung_slsi...radioExternal is not on"
echo "  this device, and ofono's binder plugin wants a HIDL radio HAL."
