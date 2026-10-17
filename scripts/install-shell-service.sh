#!/bin/bash
# Install the Lumen shell on the phone as the boot-time session: build it,
# copy it to /opt/lumen-shell, install the unit, and get phosh out of the way.
#
# Run this ON THE PHONE as root. It does not touch any partition -- making the
# phone boot Lumen from the power button is a separate, deliberate
# `fastboot flash boot` (see docs/ROADMAP.md).
set -euo pipefail

SRC=${1:-/home/droidian/lumen-shell-new}
DEST=/opt/lumen-shell

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -d "$SRC" ] || { echo "no shell source at $SRC"; exit 1; }

echo "== building in $SRC"
cmake -S "$SRC" -B "$SRC/build" -G Ninja >/dev/null
cmake --build "$SRC/build" -j"$(nproc)"

# The binary name follows the source tree: the handoff shell is lumen-shell,
# the first spike was lumen-shell-spike. Keep whichever is already installed
# as a way back.
BIN=lumen-shell
[ -f "$SRC/build/$BIN" ] || BIN=lumen-shell-spike

if [ -f "$SRC/lumen-drm-shim.c" ]; then
    echo "== the DRM pitch shim (the DPP ignores pitches[0]; see DECISIONS 027)"
    cc -O2 -shared -fPIC -o /usr/local/lib/lumen-drm-shim.so "$SRC/lumen-drm-shim.c" -ldl
elif [ -f /usr/local/lib/lumen-drm-shim.so ]; then
    echo "== the DRM pitch shim is already installed"
else
    echo "!! no lumen-drm-shim.c and no installed shim: the display will be sheared"
    exit 1
fi

echo "== installing to $DEST"
install -d "$DEST"
[ -f "$DEST/lumen-shell-spike" ] && cp -n "$DEST/lumen-shell-spike" "$DEST/lumen-shell-spike.bak" || true
install -m755 "$SRC/build/$BIN" "$DEST/$BIN"

echo "== unit"
install -m644 "$SRC/lumen-shell.service" /etc/systemd/system/lumen-shell.service
systemctl daemon-reload

# phosh is also a compositor: if it starts, the two fight over DRM master and
# whichever loses dies. Disabling is not enough on Droidian, where phosh is
# pulled in by the graphical session, so mask it.
systemctl disable --now phosh.service 2>/dev/null || true
systemctl mask phosh.service 2>/dev/null || true
systemctl set-default multi-user.target

systemctl enable lumen-shell.service
echo "== done. 'systemctl start lumen-shell' now, or reboot into it."
