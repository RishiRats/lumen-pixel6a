#!/usr/bin/env bash
# Install the AIDL-capable radio stack: libgbinder-radio and ofono-binder-plugin.
#
# Droidian ships ofono-binder-plugin 1.1.15 and libgbinder-radio 1.5.4, both from
# the HIDL era, and its ofono drop-in blocks startup forever waiting for
# android.hardware.radio@1.0::IRadio/slot1 -- a HIDL interface this Android 16
# vendor image does not publish at all. Upstream mer-hybris has AIDL support in
# both, so this is a build rather than a port (DECISIONS 058).
#
# Build first, ON THE PHONE (it is Debian arm64; no cross-compiling), reusing the
# libgbinder 1.1.54 and libglibutil 1.0.83 built for Bluetooth (DECISIONS 053):
#
#   sudo apt-get install -y --no-install-recommends libmce-glib-dev ofono-dev
#   git clone https://github.com/mer-hybris/libgbinder-radio
#   git clone https://github.com/mer-hybris/ofono-binder-plugin
#   # stage .pc files for the newer libgbinder/libglibutil, then:
#   cd libgbinder-radio   && PKG_CONFIG_PATH=/tmp/pc make -j8 release
#   cd ofono-binder-plugin && PKG_CONFIG_PATH=/tmp/pc make -j8 release
#
# Then run this with the build trees at /tmp/gb /tmp/gu /tmp/gr /tmp/obp.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root"
for d in /tmp/gb /tmp/gu /tmp/gr /tmp/obp; do
	[[ -d $d ]] || die "$d missing (see the build recipe above)"
done

PLUGIN=/usr/lib/aarch64-linux-gnu/ofono/plugins/binderplugin.so

# Our libraries live in their own prefix. The system libgbinder stays where it
# is: Droidian patched it (binder-wait needs
# gbinder_servicemanager_get_service_transport_sync, which upstream 1.1.54 does
# not have), and sensorfw links it too, so replacing it would break them.
install -d /opt/lumen-radio/lib /var/backups/lumen-ofono-orig
cp -a /tmp/gb/build/release/libgbinder.so*        /opt/lumen-radio/lib/
cp -a /tmp/gu/build/release/libglibutil.so*       /opt/lumen-radio/lib/
cp -a /tmp/gr/build/release/libgbinder-radio.so*  /opt/lumen-radio/lib/
cp -a /tmp/obp/lib/build/release/libofonobinderpluginext.so* /opt/lumen-radio/lib/

[[ -f /var/backups/lumen-ofono-orig/binderplugin.so ]] || cp -a "$PLUGIN" /var/backups/lumen-ofono-orig/
install -m644 /tmp/obp/build/release/binderplugin.so "$PLUGIN"

# 99-, not 10-: Droidian's own 20-droidian-droid-wait.conf sorts later and would
# otherwise put its binder-wait ExecStartPre back (the same drop-in ordering trap
# as DECISIONS 025). Clearing ExecStartPre also avoids binder-wait failing on the
# patched-libgbinder symbol it needs.
install -d /etc/systemd/system/ofono.service.d
cat > /etc/systemd/system/ofono.service.d/99-lumen.conf <<'CONF'
# Run upstream ofono-binder-plugin 1.1.33 / libgbinder-radio 1.6.6, which speak
# AIDL, against libgbinder 1.1.54 from /opt/lumen-radio. Droidian's packaged
# versions are HIDL-only and this vendor image publishes no HIDL radio.
# ExecStartPre is cleared: its binder-wait blocks forever on
# android.hardware.radio@1.0::IRadio/slot1. DECISIONS 058.
[Service]
Environment=LD_LIBRARY_PATH=/opt/lumen-radio/lib
ExecStartPre=
CONF

# Bring the whole stack up with the radios, so "Start radios" gives telephony.
install -m755 "$(dirname "$0")/lumen-modem-up.sh" /usr/local/sbin/lumen-modem-up
# The recovery the control panel's Modem tile calls when ofono has crashed and
# come back without the SIM (DECISIONS 061).
install -m755 "$(dirname "$0")/lumen-modem-restart.sh" /usr/local/sbin/lumen-modem-restart
# cbd and rild cannot execute without this (DECISIONS 062).
install -m755 "$(dirname "$0")/lumen-android-apex.sh" /usr/local/sbin/lumen-android-apex
install -m644 "$(dirname "$0")/lumen-modem.service" /etc/systemd/system/lumen-modem.service
install -d /etc/systemd/system/lumen-android.service.d
cat > /etc/systemd/system/lumen-android.service.d/20-modem.conf <<'CONF'
[Unit]
Wants=lumen-modem.service
CONF

systemctl daemon-reload
systemctl enable lumen-modem.service 2>/dev/null || true
echo "installed. the modem now comes up with the radios (lumen-android.service)."
echo "note: incoming calls need gnome-calls running; the shell starts it with"
echo "      --daemon at session start (DECISIONS 059)."
