#!/usr/bin/env bash
# Restart the radio side without touching the CP.
#
# What this is for: ofonod crashes (SEGV at 22:43 and an abort at 23:23 on
# 2026-10-17, both inside libgbinder's radio plugin while decoding an
# IRadioConfig indication). systemd restarts it, but the restarted ofono often
# gets only as far as the SIM's ICCID and then logs "Querying PIN
# authentication state failed" -- no NetworkRegistration, so no signal, no
# calls, and the shell honestly reports "No modem". This puts the RIL back
# first and ofono on top of it, which is the order the stack was brought up in
# (DECISIONS 058).
#
# What it deliberately does NOT do is run cbd: re-booting a live CP is the one
# thing known to make this worse, and the only recovery found from that is
# physically re-seating the SIM (DECISIONS 059). If this script does not bring
# the network back, re-seating the SIM is the next thing to try, not cbd.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root"

say() { echo "lumen-modem-restart: $*"; }

state=$(cat /sys/devices/platform/cpif/modem_state 2>/dev/null || echo UNKNOWN)
say "CP is $state (left alone)"

say "stopping ofono"
systemctl stop ofono || true

say "restarting the RIL"
systemctl stop lumen-rild 2>/dev/null || true
pkill -x rild_exynos 2>/dev/null || true
sleep 3
systemctl reset-failed lumen-rild 2>/dev/null || true
systemd-run --unit=lumen-rild /vendor/bin/hw/rild_exynos >/dev/null 2>&1 || true
for _ in $(seq 1 20); do
	pgrep -x rild_exynos >/dev/null && break
	sleep 1
done
pgrep -x rild_exynos >/dev/null || die "rild did not come back"
say "rild running"

# The RIL needs a moment with the modem before anything asks it about the SIM.
sleep 8

say "starting ofono"
systemctl start ofono
for _ in $(seq 1 30); do
	gdbus call --system -d org.ofono -o /ril_0 \
		-m org.ofono.Modem.GetProperties >/dev/null 2>&1 && break
	sleep 1
done
gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.Modem.GetProperties \
	>/dev/null 2>&1 || die "ofono did not expose /ril_0"

# Harmless to repeat, and both are needed for the radio to look for a network.
gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.Modem.SetProperty \
	Online "<true>" >/dev/null 2>&1 || true
gdbus call --system -d org.ofono -o /ril_0 -m org.ofono.RadioSettings.SetProperty \
	TechnologyPreference "<'any'>" >/dev/null 2>&1 || true

# Registration takes a few seconds once the SIM has been read.
for _ in $(seq 1 30); do
	gdbus call --system -d org.ofono -o /ril_0 \
		-m org.ofono.NetworkRegistration.GetProperties >/dev/null 2>&1 && break
	sleep 1
done

if gdbus call --system -d org.ofono -o /ril_0 \
	-m org.ofono.NetworkRegistration.GetProperties >/dev/null 2>&1; then
	say "registered:"
	gdbus call --system -d org.ofono -o /ril_0 \
		-m org.ofono.NetworkRegistration.GetProperties \
		| tr ',' '\n' | grep -E "Status|Name|Technology|Strength" | sed 's/^/  /'
else
	say "no NetworkRegistration yet -- the SIM probably needs re-seating"
	exit 1
fi
