#!/usr/bin/env bash
# Start the radios a little after boot, so the phone comes up with audio,
# Bluetooth and the modem without anyone tapping anything.
#
# This is deliberately careful. Starting the Android container at boot has
# rebooted this phone before (DECISIONS 025), and a start that reboots the
# phone would otherwise reboot it again on the next boot, and the next: a loop
# the owner cannot get out of without a laptop.
#
# So: leave a marker before starting, and clear it only once the phone has been
# up for two minutes afterwards. If the marker is still there at boot, the last
# attempt did not survive, and this one stands down and leaves the radios to
# the "Start radios" button. One bad boot costs the radios, never the phone.
set -euo pipefail

MARK=/var/lib/lumen/radios-attempt
say() { echo "lumen-radios-autostart: $*"; }

mkdir -p "$(dirname "$MARK")"

if [[ -e $MARK ]]; then
	say "the last automatic start did not survive ($(cat "$MARK" 2>/dev/null))."
	say "standing down; use Start radios in the notification panel."
	rm -f "$MARK"
	exit 0
fi

date -Is > "$MARK"
say "starting the Android container"
systemctl start lumen-android.service || say "WARNING: the container did not start"

# PulseAudio loads the droid HAL at startup, so if it came up before the
# container it has no card at all -- restart it now that the HAL is there.
systemctl restart lumen-pulseaudio.service || say "WARNING: pulseaudio did not restart"

sleep 120
rm -f "$MARK"
say "the phone survived the start; the marker is cleared"
