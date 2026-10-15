#!/usr/bin/env bash
# Watch for the Halium initrd's rescue USB gadget and classify how far the
# initrd got, using the gadget's USB serial string as a one-way status channel.
#
# The initrd's scripts/panic/telnet rewrites strings/0x409/serialnumber as it
# progresses (usb_info()). The host can read that from sysfs without root, so
# this works even when the IP link never comes up — which is the failure we
# have never been able to classify. See docs/BRINGUP.md.
#
# Usage: scripts/rescue-watch.sh [timeout_seconds]   (default 60)
set -euo pipefail

timeout=${1:-60}
deadline=$(( $(date +%s) + timeout ))

find_gadget() {
    local d vid pid
    for d in /sys/bus/usb/devices/*/; do
        [[ -r "$d/idVendor" && -r "$d/idProduct" ]] || continue
        vid=$(<"$d/idVendor"); pid=$(<"$d/idProduct")
        if [[ "$vid" == "18d1" ]]; then
            printf '%s %s %s\n' "$d" "$pid" "$(cat "$d/serial" 2>/dev/null || true)"
            return 0
        fi
    done
    return 1
}

classify() {
    local pid=$1 serial=$2
    case "$pid" in
        4ee0|4ee7|4ee1) echo "FASTBOOT/ADB ($pid) — not the rescue gadget"; return;;
    esac
    case "$serial" in
        *"Debug telnet on port"*)
            echo "STAGE 4/4 device side fully up (telnetd + udhcpd running)"
            echo "           => any failure from here is HOST-side (interface/route)";;
        *"could not setup USB as usb0 or rndis0"*)
            echo "STAGE 3/4 gadget bound, but neither rndis0 nor usb0 appeared";;
        *"halium-initrd telnet"*)
            echo "STAGE 2/4 gadget bound, script did not finish"
            echo "           => stuck in ifconfig / udhcpd / telnetd";;
        "")  echo "STAGE 1/4 enumerated but no serial string yet";;
        *)   echo "STAGE ? unrecognised serial: $serial";;
    esac
}

echo "watching for 18d1:* (timeout ${timeout}s) ..."
while (( $(date +%s) < deadline )); do
    if out=$(find_gadget); then
        read -r dev pid serial <<<"$out"
        echo
        echo "found:   18d1:$pid at ${dev}"
        echo "serial:  ${serial:-(none)}"
        echo -n "verdict: "; classify "$pid" "$serial"
        if [[ "$pid" == "d001" ]]; then
            echo
            echo "link:"; ip -br addr | grep -iE "usb|rndis|enp.*u" || echo "  (no USB net interface)"
            echo "try:  printf 'sh /lumen-diag\\n' | nc 192.168.2.15 23"
        fi
        exit 0
    fi
done

echo
echo "verdict: STAGE 0/4 nothing enumerated in ${timeout}s"
echo "         => gadget never bound: died at or before usb_setup (no UDC)"
exit 1
