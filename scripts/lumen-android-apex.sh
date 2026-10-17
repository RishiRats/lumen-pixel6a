#!/usr/bin/env bash
# Bind Android's bionic and ICU apexes into /apex, AFTER the container is up.
#
# Why this is a separate thing from lumen-android-prepare, which also does it:
# /apex is a symlink to /android/apex, and the container mounts a fresh tmpfs
# there when it starts. So prepare's binds -- made before lxc-start -- either
# fail outright ("mkdir: cannot create directory '/apex/com.android.runtime':
# Read-only file system", because /android is still the read-only system image)
# or are covered up by the container's own tmpfs a moment later.
#
# Everything downstream then breaks at once, which is exactly what the owner
# saw on 2026-10-18: /system/bin/linker64 is a symlink into
# /apex/com.android.runtime/bin, so with the bind missing every Android binary
# fails to execute -- cbd with "cannot execute: required file not found", and
# with it the modem, and anything else that needs bionic.
#
# The payloads are already extracted and loop-mounted by prepare; this only
# re-does the two bind mounts, so it is cheap and safe to run as often as you
# like.
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }

bind() {
	local src=$1 dst=$2 what=$3
	[[ -d $src ]] || { echo "lumen-android-apex: no $src, skipping $what"; return 0; }
	mkdir -p "$dst"
	if mountpoint -q "$dst"; then
		echo "lumen-android-apex: $what already bound"
		return 0
	fi
	mount --bind "$src" "$dst"
	echo "lumen-android-apex: $what bound at $dst"
}

bind /var/lumen/apex-runtime /apex/com.android.runtime bionic
bind /var/lumen/apex-i18n    /apex/com.android.i18n    ICU

# The one thing everything else depends on.
if [[ -x /apex/com.android.runtime/bin/linker64 ]]; then
	echo "lumen-android-apex: linker64 is executable -- Android binaries can run"
else
	echo "lumen-android-apex: WARNING: no linker64; Android binaries will not run" >&2
	exit 1
fi
