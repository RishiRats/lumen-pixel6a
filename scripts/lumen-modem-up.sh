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

# cbd, rfsd and rild are Android binaries: their interpreter is
# /system/bin/linker64, which is a symlink into /apex/com.android.runtime. The
# container mounts a tmpfs over /apex when it starts, so that bind has to be
# re-made afterwards or every one of them fails with the unhelpful
# "cannot execute: required file not found" (DECISIONS 062). Self-heal rather
# than fail: this is the single most common reason the modem does not come up.
if [[ ! -x /apex/com.android.runtime/bin/linker64 ]]; then
	echo "bionic is not bound at /apex; rebinding it"
	/usr/local/sbin/lumen-android-apex || die "no linker64: Android binaries cannot run"
fi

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

# 3. serve the modem's remote-filesystem requests BEFORE booting the CP. The CP
#    fetches NV and calibration from the AP during its own init, and without
#    rfsd holding the channel the kernel just logs
#    "umts_rfs0 ... rx_demux fail (err -19)" while the modem talks to nobody.
if ! pgrep -x rfsd >/dev/null; then
	systemctl reset-failed lumen-rfsd.service 2>/dev/null || true
	systemd-run --unit=lumen-rfsd /vendor/bin/rfsd >/dev/null 2>&1 || true
	for _ in $(seq 1 10); do pgrep -x rfsd >/dev/null && break; sleep 1; done
fi
pgrep -x rfsd >/dev/null && echo "rfsd running" || echo "WARNING: rfsd did not start"

# 4. boot the CP -- but ONLY if it is not already up.
#
# Re-running cbd on a live modem is actively harmful (DECISIONS 059): the CP
# reboots, ofono then fails with "Querying PIN authentication state failed", the
# SIM reads only as far as its ICCID, and the dialler greys out. The only
# recovery found was physically re-seating the SIM. So this whole script is
# idempotent: run it as often as you like, it will not disturb a working stack.
state=$(cat /sys/devices/platform/cpif/modem_state 2>/dev/null || echo UNKNOWN)
if [[ "$state" == ONLINE ]]; then
	echo "CP already ONLINE, leaving it alone"
else
	echo "booting the CP..."
	# Not -d: with -d cbd forks and the exit status tells us nothing.
	/vendor/bin/cbd -t s5100sit -P by-name/modem -bs -me \
		-B umts_boot0 -D umts_dm0 || die "cbd failed (see logcat -s cbd)"
fi

for _ in $(seq 1 20); do
	[[ "$(cat /sys/devices/platform/cpif/modem_state)" == ONLINE ]] && break
	sleep 1
done
state=$(cat /sys/devices/platform/cpif/modem_state)
echo "modem_state: $state"
[[ "$state" == ONLINE ]] || die "CP did not come online"

# 4. ofono must not be left pointing at a modem we are about to disturb.
#    (No-op when the CP was already up and we skipped the boot.)


# 5. the RIL. It needs /linkerconfig/ld.config.txt to exist or it dies five
#    seconds in, unable to find libicuuc.so from the i18n apex (DECISIONS 057).
#
#    CAVEAT: the generated config does not match our /android/ bind-mount layout,
#    so while it is mounted `/system/bin/service` and `lshal` cannot link at all.
#    PulseAudio is unaffected (verified across a restart). /linkerconfig is a
#    tmpfs, so this lasts only until the next reboot. Generating a layout-correct
#    config in lumen-android-prepare is the proper fix and would also silence the
#    linker warning every hybris client prints.
if [[ ! -s /linkerconfig/ld.config.txt ]]; then
	mkdir -p /linkerconfig
	mount -t tmpfs tmpfs /linkerconfig 2>/dev/null || true
	/apex/com.android.runtime/bin/linkerconfig --target /linkerconfig >/dev/null 2>&1 \
		|| echo "note: linkerconfig failed; the RIL will not stay up"
fi

# Run it ourselves rather than via init's ril-daemon: that service runs it as
# user radio, where it still dies, and it needs no -l because
# vendor.rild.libpath is already libsitril.so.
if ! pgrep -x rild_exynos >/dev/null; then
	systemctl reset-failed lumen-rild.service 2>/dev/null || true
	systemd-run --unit=lumen-rild /vendor/bin/hw/rild_exynos >/dev/null 2>&1
	for _ in $(seq 1 20); do
		pgrep -x rild_exynos >/dev/null && break
		sleep 1
	done
fi
pgrep -x rild_exynos >/dev/null && echo "rild running" || echo "WARNING: rild did not start"

# 6. ofono, with the AIDL-capable plugin from /opt/lumen-radio (DECISIONS 058).
# Idempotent here too: restarting ofono on a working stack loses the SIM state
# it took a re-seat to get (DECISIONS 059).
if gdbus call --system -d org.ofono -o /ril_0 \
	-m org.ofono.Modem.GetProperties >/dev/null 2>&1; then
	echo "ofono already has /ril_0, not restarting it"
else
	systemctl restart ofono
fi
# Wait for the modem object itself, not just for org.ofono to answer: the name
# appears several seconds before /ril_0 does.
for _ in $(seq 1 30); do
	gdbus call --system -d org.ofono -o /ril_0 \
		-m org.ofono.Modem.GetProperties >/dev/null 2>&1 && break
	sleep 1
done

if gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.Modem.GetProperties >/dev/null 2>&1; then
	echo "ofono has the modem:"
	gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.Modem.GetProperties \
		| tr ',' '\n' | grep -E "Online|Powered|Revision" | sed 's/^/  /'
	# Powering the radio on is what lets it register once a SIM is in. Harmless
	# to repeat, unlike everything above.
	gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.Modem.SetProperty \
		Online "<true>" >/dev/null 2>&1 || true
	# Registration needs more than LTE on some networks; 'any' lets it fall back.
	gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.RadioSettings.SetProperty \
		TechnologyPreference "<'any'>" >/dev/null 2>&1 || true
	echo "  SIM: $(gdbus call --system -d org.ofono -o /ril_0 \
		-m org.ofono.SimManager.GetProperties 2>/dev/null | head -c 200)"
else
	echo "WARNING: ofono did not expose /ril_0 -- see journalctl -u ofono"
fi
