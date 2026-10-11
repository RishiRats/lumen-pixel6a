#!/usr/bin/env bash
# Build Lumen's boot ramdisk: Halium's prebuilt initrd plus a small overlay.
#
# Halium's initramfs (dynparts-lvm release) already loads the GKI vendor_boot
# modules (modules.load via kmod modprobe, which also applies module.param=
# options from /proc/cmdline). It then sleeps only 1 s before looking up
# userdata once. On the Pixel 6a the UFS driver (ufs-exynos-gs, a vendor_boot
# module) probes asynchronously, so we wait for the userdata partition
# instead, as LuneOS's bluejay port does.
#
# Overlay, not repack: a second gzip'd cpio appended to the original. The
# kernel unpacks both, later entries win, and the prebuilt stays byte-identical.
#
# Usage: scripts/make-initrd.sh <initrd.img-touch-arm64> <out.img>
set -euo pipefail

SHA256=a3879f0c87acd4626c2a3673d20dd0e8c38005eb7bae7b370e3750bc3dde420a   # dynparts-lvm, 2026-07-13
WAIT_S=20
DEBUG_INIT=${DEBUG_INIT:-$HOME/lumen-work/lumen-debug-init}

die() { echo "error: $*" >&2; exit 1; }
[[ $# -eq 2 ]] || die "usage: $0 <initrd.img-touch-arm64> <out.img>"
in=$1 out=$2
echo "$SHA256  $in" | sha256sum -c --quiet || die "$in is not the pinned Halium initrd"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$work/ovl/scripts"
(cd "$work/src" && gzip -dc "$in" | cpio -id --quiet scripts/halium)

# Replace the fixed 1 s sleep after module loading with a bounded wait.
cp "$work/src/scripts/halium" "$work/ovl/scripts/halium"

# Make tell_kmsg ALSO append to a persistent trace file on userdata (mounted at
# /tmpmnt during mountroot), so if the initrd hangs, the last marker written to
# disk shows exactly where. Read /lumen-initrd-trace.log on userdata via rescue.
python3 - "$work/ovl/scripts/halium" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = ('tell_kmsg() {\n'
       '\t# Echos a string into /dev/kmsg, ignoring errors.\n'
       '\techo "initrd: $1" >/dev/kmsg || true\n}')
new = ('tell_kmsg() {\n'
       '\t# Echos a string into /dev/kmsg, ignoring errors.\n'
       '\techo "initrd: $1" >/dev/kmsg || true\n'
       '\t[ -n "$LUMEN_TRACE" ] && { echo "$(cat /proc/uptime 2>/dev/null | cut -d. -f1)s: $1" >> "$LUMEN_TRACE" 2>/dev/null; sync; } || true\n'
       '}')
if s.count(old) != 1:
    sys.exit("tell_kmsg definition not found exactly once")
open(p, "w").write(s.replace(old, new))
PY
patch=$(cat <<EOF
	tell_kmsg "Finished loading kernel modules"
	# Lumen: UFS probes asynchronously on Tensor; wait for userdata (max ${WAIT_S}s).
	i=0
	while [ \$i -lt $((WAIT_S * 5)) ]; do
		[ -e /dev/disk/by-partlabel/userdata ] && break
		udevadm settle --timeout=1 2>/dev/null || sleep 0.2
		i=\$((i + 1))
	done
	if [ -e /dev/disk/by-partlabel/userdata ]; then
		tell_kmsg "lumen: userdata appeared after ~\$((i / 5))s"
	else
		tell_kmsg "lumen: userdata did not appear within ${WAIT_S}s"
	fi
	# Lumen: mount the (unused, erased) metadata partition at /lumen-trace NOW
	# so every later tell_kmsg marker lands on persistent storage. Deliberately
	# NOT userdata: the initrd runs e2fsck/resize2fs on userdata, and holding it
	# mounted would be unsafe. Nothing else touches metadata.
	mkdir -p /lumen-trace 2>/dev/null
	if mount -o rw /dev/disk/by-partlabel/metadata /lumen-trace 2>/dev/null; then
		LUMEN_TRACE=/lumen-trace/lumen-trace.log
		export LUMEN_TRACE
		echo "=== lumen boot trace \$(cat /proc/uptime | cut -d. -f1)s ===" >> \$LUMEN_TRACE
		sync
		tell_kmsg "lumen: trace mounted at /lumen-trace"
	fi
	# Debug: 'lumen.shell' on the kernel cmdline stops here (drivers loaded,
	# USB available) and opens the NCM rescue shell: telnet 192.168.2.15.
	# Writing 'continue' to /init-ctl/stdin resumes the normal boot.
	if grep -qw lumen.shell /proc/cmdline; then
		tell_kmsg "lumen: lumen.shell requested, opening rescue shell"
		panic "lumen.shell requested"
	fi
EOF
)
python3 - "$work/ovl/scripts/halium" "$patch" <<'PY'
import sys
path, new = sys.argv[1], sys.argv[2]
s = open(path).read()
old = '\ttell_kmsg "Finished loading kernel modules"\n\tsleep 1\n'
if s.count(old) != 1:
    sys.exit("patch anchor not found exactly once in scripts/halium")
open(path, "w").write(s.replace(old, new + "\n"))
PY
sh -n "$work/ovl/scripts/halium" || die "patched scripts/halium has a syntax error"

# Debug: 'lumen.reboot_after=<s>' warm-reboots (via kernel panic) after <s> seconds,
# whatever state boot is in. It runs as the first init-top script, so it also
# covers hangs in udev/module loading. A warm reboot keeps pstore, so the next
# stock boot's bugreport has this boot's kernel log in LAST KMSG (a long
# power-key reset doesn't). Pair it with panic=10 for kernel panics.
(cd "$work/src" && gzip -dc "$in" | cpio -id --quiet scripts/init-top/ORDER)
mkdir -p "$work/ovl/scripts/init-top"
cat > "$work/ovl/scripts/init-top/lumen-timer" <<'TIMER'
#!/bin/sh
[ "$1" = prereqs ] && exit 0
for x in $(cat /proc/cmdline); do
	case $x in
	lumen.reboot_after=*)
		echo 1 > /proc/sys/kernel/sysrq
		# Plain path writes. (Opening these files early so the timer would
		# survive switch_root broke USB gadget setup on the 6a: 2026-10-10.)
		( sleep "${x#*=}"
		  echo "initrd: lumen: reboot_after expired, forcing panic" > /dev/kmsg
		  echo 5 > /proc/sys/kernel/panic; echo c > /proc/sysrq-trigger ) &
		echo "initrd: lumen: warm reboot scheduled in ${x#*=}s" > /dev/kmsg
		;;
	esac
done
TIMER
chmod 755 "$work/ovl/scripts/init-top/lumen-timer"
{ printf '%s\n' '/scripts/init-top/lumen-timer "$@"' '[ -e /conf/param.conf ] && . /conf/param.conf'
  cat "$work/src/scripts/init-top/ORDER"; } > "$work/ovl/scripts/init-top/ORDER"

# The panic handler's USB rescue shell (telnet 192.168.2.15) uses RNDIS, which
# GKI doesn't have (Google dropped it after device-side CVEs). Use NCM
# instead: its interface is usb0, which the script already falls back to.
(cd "$work/src" && gzip -dc "$in" | cpio -id --quiet scripts/panic/telnet)
mkdir -p "$work/ovl/scripts/panic"
sed -e 's/rndis\.usb0/ncm.usb0/g' -e '/rndis_bam/d' \
    "$work/src/scripts/panic/telnet" > "$work/ovl/scripts/panic/telnet"
chmod 755 "$work/ovl/scripts/panic/telnet"
grep -q 'ncm.usb0' "$work/ovl/scripts/panic/telnet" || die "NCM patch didn't apply"
# Pixel 6a: the USB-C controller turns on device mode around 2.9 s, and
# dwc3-exynos-otg waits only ~50-100 ms for a gadget driver ("Can't wait gadget
# start!"). If our gadget binds later, the host never sees it (intermittent).
# Restarting the device session after binding (b_sess 0 -> 1) fixes that. Android's
# USB HAL uses the same sysfs knob.
python3 - "$work/ovl/scripts/panic/telnet" <<'PY'
import sys
path = sys.argv[1]
s = open(path).read()
old = '    echo "$(ls /sys/class/udc | grep -v dummy | head -1)" > $GADGET_DIR/g1/UDC\n'
new = old + """    B_SESS=/sys/devices/platform/11110000.usb/dwc3_exynos_otg_b_sess
    UDCDIR=$(ls -d /sys/class/udc/*/ 2>/dev/null | grep -v dummy | head -1)
    # Loop the device-session restart until the host enumerates us (state
    # 'configured'), up to ~40s. The USB-C role switch races the gadget bind;
    # one try is unreliable on the 6a, so keep re-triggering.
    i=0
    while [ $i -lt 8 ]; do
        [ "$(cat ${UDCDIR}state 2>/dev/null)" = configured ] && break
        if [ -e $B_SESS ]; then echo 0 > $B_SESS; sleep 1; echo 1 > $B_SESS; fi
        echo "lumen: USB session restart $i state=$(cat ${UDCDIR}state 2>/dev/null)" > /dev/kmsg
        # Enumeration takes 1-3s; wait it out before retrying, otherwise each
        # restart kills the host handshake mid-flight and it never completes.
        j=0
        while [ $j -lt 6 ]; do
            [ "$(cat ${UDCDIR}state 2>/dev/null)" = configured ] && break
            sleep 1
            j=$((j + 1))
        done
        i=$((i + 1))
    done
    echo "lumen: USB final state=$(cat ${UDCDIR}state 2>/dev/null)" > /dev/kmsg
"""
if s.count(old) != 1:
    sys.exit("UDC bind line not found exactly once in panic/telnet")
open(path, "w").write(s.replace(old, new))
PY
sh -n "$work/ovl/scripts/panic/telnet" || die "patched panic/telnet has a syntax error"

# Debug init wrapper: with 'lumen.debuginit' on the cmdline, an init-bottom hook
# drops a static busybox + the wrapper into the rootfs just before switch_root,
# so `init=/lumen-debug-init` brings up NCM USB + telnet DURING the real boot
# (telnet 192.168.2.77) and we can watch systemd live. No rescue-shell install.
(cd "$work/src" && gzip -dc "$in" | cpio -id --quiet bin/busybox scripts/init-bottom/ORDER 2>/dev/null) || true
mkdir -p "$work/ovl/bin" "$work/ovl/scripts/init-bottom"
cp "$work/src/bin/busybox" "$work/ovl/bin/busybox"
cp "$DEBUG_INIT" "$work/ovl/lumen-debug-init"
chmod 755 "$work/ovl/lumen-debug-init"
cat > "$work/ovl/scripts/init-bottom/lumen-debug" <<'DBG'
#!/bin/sh
[ "$1" = prereqs ] && exit 0
grep -qw lumen.debuginit /proc/cmdline || exit 0
cp /bin/busybox "${rootmnt}/lumen-busybox" && chmod 755 "${rootmnt}/lumen-busybox"
cp /lumen-debug-init "${rootmnt}/lumen-debug-init" && chmod 755 "${rootmnt}/lumen-debug-init"
echo "lumen-debug: installed debug init into rootfs" > /dev/kmsg
DBG
chmod 755 "$work/ovl/scripts/init-bottom/lumen-debug"
# 'lumen.preswitch': init-bottom runs AFTER mountroot() (so all the Halium
# Android-image / binder / overlay setup is done) and BEFORE switch_root. If
# this brings up the telnet rescue, the hang is in systemd; if the boot never
# gets here, the hang is in the initrd's mountroot (Android setup).
cat > "$work/ovl/scripts/init-bottom/lumen-preswitch" <<'PSW'
#!/bin/sh
[ "$1" = prereqs ] && exit 0
grep -qw lumen.preswitch /proc/cmdline || exit 0
echo "lumen-preswitch: reached init-bottom (mountroot done), opening telnet" > /dev/kmsg
. /scripts/panic/telnet
PSW
chmod 755 "$work/ovl/scripts/init-bottom/lumen-preswitch"
{ printf '%s\n' '/scripts/init-bottom/lumen-debug "$@"' '/scripts/init-bottom/lumen-preswitch "$@"'
  cat "$work/src/scripts/init-bottom/ORDER" 2>/dev/null; } > "$work/ovl/scripts/init-bottom/ORDER"

(cd "$work/ovl" && find . -mindepth 1 | sort | cpio -o -H newc --owner=0:0 --quiet | gzip -9n) > "$work/overlay.cpio.gz"
cat "$in" "$work/overlay.cpio.gz" > "$out"
echo "$out: Halium initrd + overlay (wait for userdata up to ${WAIT_S}s; NCM rescue shell)"
