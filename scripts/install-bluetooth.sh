#!/usr/bin/env bash
# Install Bluetooth support on the phone: the vhci transport module, and a
# bluebinder that can talk to this device's AIDL Bluetooth HAL.
#
# Why any of this is needed (DECISIONS 053):
#  - The GKI has CONFIG_BT=m but no CONFIG_BT_HCIVHCI, so there is no virtual HCI
#    transport and /sys/class/bluetooth stays empty. kernel/lumen_defconfig now
#    sets CONFIG_BT_HCIVHCI=m and scripts/kernel-build.sh keeps the .ko.
#  - Droidian's bluebinder 1.0.17 speaks HIDL android.hardware.bluetooth@1.0,
#    which this Android 16 vendor image does not provide at all; it publishes
#    AIDL android.hardware.bluetooth.IBluetoothHci/default. Upstream bluebinder
#    has an AIDL path, but it needs libgbinder >= 1.1.42 for the VINTF stability
#    API, and Droidian ships 1.1.33 -- hence the private copies under /opt/lumen-bt
#    rather than replacing the system libraries that ofono and sensorfw link to.
#  - libgbinder picks its servicemanager protocol from ApiLevel in /etc/gbinder.d.
#    Droidian sets 33 (Android 13); this vendor image is Android 16, so every AIDL
#    lookup failed with "Failed to connect to bluetooth binder service" until
#    ApiLevel=36 was set.
#
# Run ON THE PHONE as root, with the build artefacts already copied to /tmp:
#   hci_vhci.ko, and the built libgbinder/libglibutil/bluebinder (see
#   docs/DECISIONS.md 053 for the build recipe).
set -euo pipefail

KVER=$(uname -r)
die() { echo "error: $*" >&2; exit 1; }
[[ $EUID -eq 0 ]] || die "run as root"

# 1. the vhci module, loaded on every boot
[[ -f /tmp/hci_vhci.ko ]] || die "/tmp/hci_vhci.ko missing"
install -d "/lib/modules/$KVER/extra"
install -m644 /tmp/hci_vhci.ko "/lib/modules/$KVER/extra/hci_vhci.ko"
depmod -a "$KVER"
echo hci_vhci > /etc/modules-load.d/lumen-bluetooth.conf

# 2. the binder API level this vendor image actually is
cat > /etc/gbinder.d/99-lumen-android-16.conf <<'CONF'
# The vendor image on this 6a is Android 16 (API 36). Droidian ships
# 13-android-t.conf with ApiLevel=33, which makes libgbinder speak an older
# servicemanager protocol than the device expects, and every AIDL lookup fails.
[General]
ApiLevel=36
CONF

# 3. run our bluebinder, with its own libraries, in place of the distro's
install -d /etc/systemd/system/bluebinder.service.d
cat > /etc/systemd/system/bluebinder.service.d/10-lumen.conf <<'CONF'
# Droidian's bluebinder is HIDL-only and this device is AIDL-only, so run the
# upstream build from /opt/lumen-bt. LD_LIBRARY_PATH keeps its newer libgbinder
# away from everything else that links the system one.
#
# Pulled in BY the container, not by multi-user.target: the Bluetooth HAL is an
# Android service inside the container, and the container must not start at boot
# (scripts/lumen-android.service, DECISIONS 025 -- it reboot-looped the phone).
# So Bluetooth arrives when the radios do, i.e. when "Start radios" is tapped.
#
# ExecStartPre is cleared because Droidian's /usr/bin/waitforservice core-dumps
# here (linker_tls unregister_tls_module CHECK failure under libhybris), which
# fails the unit even when the service it waited for is running. Nothing replaces
# it: the unit runs with DevicePolicy=closed, so a shell wait loop cannot even
# open /dev/null, and bluebinder exits cleanly when the HAL is not up yet.
# Restart=on-failure retries every 5 s until the container's HAL answers.
[Unit]
After=lumen-android.service
PartOf=lumen-android.service

[Service]
Environment=LD_LIBRARY_PATH=/opt/lumen-bt/lib
ExecStartPre=
ExecStart=
ExecStart=/opt/lumen-bt/sbin/bluebinder
Restart=on-failure
RestartSec=5
# Droidian's unit runs DevicePolicy=strict and allows only /dev/hwbinder, because
# it was written for the HIDL HAL. The AIDL service lives on /dev/binder, so
# without this bluebinder dies with "Can't open /dev/binder: Operation not
# permitted" no matter what else is right.
DeviceAllow=/dev/binder rw
DeviceAllow=/dev/null rw
# ExecStartPost is cleared too: Droidian's bluebinder_post.sh only exists to dig
# the adapter address out of Android properties, and it hangs here because its
# getprop wrapper cannot run under this unit's device policy, leaving the unit
# stuck "activating" forever even though bluebinder and hci0 are fine. The AIDL
# HAL hands us the real address anyway (AC:3E:B1:16:B5:DC on this phone).
ExecStartPost=

install -d /etc/systemd/system/lumen-android.service.d
cat > /etc/systemd/system/lumen-android.service.d/10-bluetooth.conf <<'CONF'
# Bring Bluetooth up with the radios.
[Unit]
Wants=bluebinder.service
CONF

systemctl daemon-reload
# deliberately NOT enabled at multi-user.target: see above
systemctl disable bluebinder.service 2>/dev/null || true
modprobe hci_vhci 2>/dev/null || true
# The container is already running in the session where this is first installed.
systemctl restart bluebinder.service 2>/dev/null || true
sleep 5
echo "adapters: $(ls /sys/class/bluetooth/ 2>/dev/null | tr '\n' ' ')"
