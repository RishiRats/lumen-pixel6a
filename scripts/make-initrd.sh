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
		# Open the trigger files now: after switch_root /proc is moved into
		# the new root, but already-open descriptors keep working, so this
		# timer also covers hangs in Debian/systemd.
		( exec 3>/proc/sys/kernel/panic 4>/proc/sysrq-trigger 5>/dev/kmsg
		  sleep "${x#*=}"
		  echo "initrd: lumen: reboot_after expired, forcing panic" >&5
		  echo 5 >&3; echo c >&4 ) &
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
# Binding the gadget can race the USB-C controller switching the port to
# device mode (dwc3: "Can't wait gadget start!"), and then the host never
# sees it: intermittent on the 6a. Re-bind until the host enumerates us.
python3 - "$work/ovl/scripts/panic/telnet" <<'PY'
import sys
path = sys.argv[1]
s = open(path).read()
old = '    echo "$(ls /sys/class/udc | grep -v dummy | head -1)" > $GADGET_DIR/g1/UDC\n'
new = '''    udc_name="$(ls /sys/class/udc | grep -v dummy | head -1)"
    n=0
    while [ $n -lt 6 ]; do
        echo "$udc_name" > $GADGET_DIR/g1/UDC
        # Enumeration takes several seconds on the 6a; only re-bind after 20s.
        t=0
        while [ $t -lt 20 ]; do
            [ "$(cat /sys/class/udc/$udc_name/state 2>/dev/null)" = "configured" ] && break 2
            sleep 1
            t=$((t + 1))
        done
        echo "lumen: USB not enumerated (state $(cat /sys/class/udc/$udc_name/state 2>/dev/null)), re-binding" > /dev/kmsg
        echo "" > $GADGET_DIR/g1/UDC
        sleep 1
        n=$((n + 1))
    done
'''
if s.count(old) != 1:
    sys.exit("UDC bind line not found exactly once in panic/telnet")
open(path, "w").write(s.replace(old, new))
PY
sh -n "$work/ovl/scripts/panic/telnet" || die "patched panic/telnet has a syntax error"

(cd "$work/ovl" && find . -mindepth 1 | sort | cpio -o -H newc --owner=0:0 --quiet | gzip -9n) > "$work/overlay.cpio.gz"
cat "$in" "$work/overlay.cpio.gz" > "$out"
echo "$out: Halium initrd + overlay (wait for userdata up to ${WAIT_S}s; NCM rescue shell)"
