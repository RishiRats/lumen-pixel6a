#!/usr/bin/env bash
# Bring up audio on the 6a by hand, and optionally play a test tone.
#
# Run ON THE PHONE as root. Needs a boot whose initrd loads trusty-ipc before
# trusty-virtio (DECISIONS 046) -- without that there is no AoC and no sound
# card at all.
#
# Why each step is needed (DECISIONS 047):
#  1. aoc_core's `aoc_autoload_firmware` module parameter defaults to FALSE and
#     nothing on Lumen sets it, so the AoC firmware is never requested. Writing
#     a name to the driver's `firmware` sysfs attribute calls start_firmware_load()
#     directly. /vendor must be mounted by then (firmware_class.path=/vendor/firmware),
#     which is why this cannot run from the initrd.
#  2. The speaker is on TDM_RX_0, not I2S_0_RX: /vendor/etc/audio_platform_configuration.xml
#     says `OUT_SPEAKER_BE_CFG intf_name="TDM_RX_0"`. Routing EP1 to I2S_0_RX binds
#     the AoC to sink 1 and is silent; TDM_0_RX binds to sink 0.
#  3. Writes must be SMALL. aoc_audio_write() rejects the write outright when
#     `aoc_ring_bytes_available_to_write() < count`, so a default 15360-byte
#     period fails with EFAULT ("inconsistent write/read pointers, avail = 0").
#     --period-size=480 --buffer-size=1920 works. speaker-test ignores those
#     flags and always fails; use aplay.
set -euo pipefail

AOC=/sys/devices/platform/19000000.aoc
die() { echo "error: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root"

if [[ "$(cat "$AOC/revision" 2>/dev/null | head -1)" == "Offline" ]]; then
	[[ -r /vendor/firmware/aoc.bin ]] || die "/vendor/firmware/aoc.bin not readable (is /vendor mounted?)"
	echo "loading AoC firmware..."
	# This write blocks while the AoC boots.
	echo aoc.bin > "$AOC/firmware"
	for _ in $(seq 1 20); do
		grep -q "HW Revision" "$AOC/revision" 2>/dev/null && break
		sleep 1
	done
fi
echo "AoC: $(tr '\n' ' ' < "$AOC/revision")"
[[ -e /dev/snd/controlC0 ]] || die "no sound card appeared"

echo "routing EP1 -> TDM_0_RX -> speaker"
amixer -c0 cset name='I2S_0_RX Mixer EP1' 0            >/dev/null
amixer -c0 cset name='TDM_0_RX Mixer EP1' 1            >/dev/null
amixer -c0 cset name='AMP Enable' 1                    >/dev/null
amixer -c0 cset name='AoC Speaker Sink Channel Bitmap' 1 >/dev/null
amixer -c0 cset name='PCM Playback Switch' 1           >/dev/null
amixer -c0 cset name='PCM Playback Volume' 100%        >/dev/null

# The cs35l41 speaker amps. There are TWO (spi13.0 and spi13.1, the "R " controls
# are the second one) and they are codecs of card 0, so their controls sit
# alongside the AoC's. None of this produced audible sound yet -- see DECISIONS 047.
#  - 'Main AMP Enable Switch' is NOT the same as 'AMP Enable', and defaults OFF.
#  - 'PCM Source' defaults to 'DSP', routing through the speaker-protection
#    firmware, whose FIRMWARE_STATE reads 0x00. 'ASP' bypasses it to the DAC.
#  - 'AMP PCM Gain' is already at its max of 20; 'Digital PCM Volume' is not.
amixer -c0 cset name='PCM Source' 0                    >/dev/null   # 0 = ASP, 1 = DSP
amixer -c0 cset name='Main AMP Enable Switch' 1        >/dev/null
amixer -c0 cset name='R Main AMP Enable Switch' 1      >/dev/null || true
amixer -c0 cset name='Hibernate Switch' 0              >/dev/null || true
amixer -c0 cset name='R Hibernate Switch' 0            >/dev/null || true
amixer -c0 cset name='Digital PCM Volume' 100%         >/dev/null || true
amixer -c0 cset name='R Digital PCM Volume' 100%       >/dev/null || true

if [[ "${1:-}" == "--tone" ]]; then
	secs=${2:-6}
	echo "playing ${secs}s 440 Hz tone"
	python3 - "$secs" <<'PY'
import math, struct, sys, wave
secs = int(sys.argv[1])
w = wave.open("/tmp/lumen-tone.wav", "w")
w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
w.writeframes(b"".join(struct.pack("<hh", v, v) for v in
	(int(22000 * math.sin(2 * math.pi * 440 * i / 48000)) for i in range(48000 * secs))))
w.close()
PY
	aplay -D hw:0,0 -f S16_LE -r 48000 -c 2 \
		--period-size=480 --buffer-size=1920 /tmp/lumen-tone.wav
fi
