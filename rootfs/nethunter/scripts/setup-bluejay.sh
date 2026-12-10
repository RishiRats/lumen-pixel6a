#!/bin/sh
# Wire up the bluejay adaptation inside the NetHunter Pro rootfs (DECISIONS 068).
# Runs in the arm64 chroot under debos. /bin/sh, not bash: this executes inside
# the target rootfs, and we do not want to depend on bash being pulled in.
set -eu

HOSTNAME_WANTED=${1:-nethunter}
echo "$HOSTNAME_WANTED" > /etc/hostname

# ---------------------------------------------------------------------------
# Lumen's own units, carried over from the Droidian build (rootfs/overlay/).
# ---------------------------------------------------------------------------
systemctl enable lumen-usb-net.service
systemctl enable lumen-android-prepare.service

# Droidian's RNDIS-only tethering fights our NCM gadget. Harmless to mask on
# Kali, where the unit does not exist.
systemctl mask usb-tethering.service || true

# The overlay ships a no-op stub at /etc/systemd/system/lxc@android.service
# that shadows lxc-android's unit (DECISIONS 025). Several units Require= it,
# so it stays ENABLED but does nothing: the container is started by hand with
#   sudo /usr/local/sbin/lumen-android-prepare && sudo lxc-start -n android
# until the graphics stack is trusted on this userland.
systemctl enable lxc@android.service || true

# ---------------------------------------------------------------------------
# Audio: PulseAudio, not PipeWire.
#
# Droid audio goes through module-droid, which is a PulseAudio module with no
# PipeWire equivalent, so Kali's PipeWire session managers must not claim the
# devices. Masking globally (--global) covers every user session, including the
# phosh user, without touching the system instance.
# ---------------------------------------------------------------------------
systemctl --global mask pipewire.service pipewire.socket \
    pipewire-pulse.service pipewire-pulse.socket wireplumber.service || true
systemctl --global enable pulseaudio.service pulseaudio.socket || true

# ---------------------------------------------------------------------------
# Mountpoints the Android container binds into (see the lxc config below).
# lumen-android-prepare creates the runtime ones; these have to exist in the
# image so the binds resolve on a cold first boot.
# ---------------------------------------------------------------------------
mkdir -p /android/data /apex /odm /vendor_dlkm /vendor /system_ext

# ---------------------------------------------------------------------------
# Measured Android-container fixes, carried over verbatim from
# scripts/make-rootfs.sh (DECISIONS 021/022/025). Every line here cost a
# debugging session; do not "clean up" without reading those entries.
# ---------------------------------------------------------------------------
cfg=/var/lib/lxc/android/config
if [ -f "$cfg" ] && ! grep -q "Lumen:" "$cfg"; then
    cat >> "$cfg" <<'LXCCFG'

# ---- Lumen fixes, all measured on bluejay 2026-10-15 (DECISIONS 021) --------
# Lumen: this kernel has no IPC_NS. CONFIG_IPC_NS needs SYSVIPC, which is KMI
# poison on Tensor: enabling it shifts core struct CRCs and then no stock
# vendor module loads at all. LXC clones ipc by default, which fails with
# "Invalid argument - Failed to clone a new set of namespaces", so name the
# namespaces explicitly. Android uses binder, not SysV IPC, so nothing is lost.
# (lxc.namespace.keep did NOT work; this does.)
#
# Lumen: and NO pid namespace either (DECISIONS 022). mali_kbase stores the GPU
# client's GLOBAL tgid in the kbase context, then looks it up with
# find_get_pid(), resolved in the CALLER's pid namespace. Those agree only in
# the init pid namespace. Inside one the lookup returns NULL and the Pixel
# platform glue dereferences it unchecked:
#   gpu_dvfs_kctx_init+0x50  ldr x9, [x8, #2104]   x8 = NULL  -> kernel oops
# which reset the phone on every container start.
lxc.namespace.clone = mnt uts net

# Lumen: lxc.autodev = 0 over a bare tmpfs /dev leaves no device nodes, so LXC
# cannot set up init's stdio -- "Can't open /dev/null", then init dies on
# SIGHUP. Bind the host nodes in.
lxc.mount.entry = /dev/null dev/null none bind,create=file 0 0
lxc.mount.entry = /dev/zero dev/zero none bind,create=file 0 0
lxc.mount.entry = /dev/full dev/full none bind,create=file,optional 0 0
lxc.mount.entry = /dev/random dev/random none bind,create=file,optional 0 0
lxc.mount.entry = /dev/urandom dev/urandom none bind,create=file,optional 0 0

# Lumen: Android init reboots the HOST when a HAL fails fatally
# (InitFatalReboot -> "Reboot ending, jumping to kernel"). Dropping sys_boot
# makes that reboot(2) fail instead.
lxc.cap.drop = mac_admin mac_override sys_boot
LXCCFG
fi

# ---------------------------------------------------------------------------
# The default user needs the device groups Phosh and hybris touch. Upstream
# created the user already (scripts/setup-user.sh), so only add groups.
# ---------------------------------------------------------------------------
u=kali
if id "$u" >/dev/null 2>&1; then
    for g in video render audio input bluetooth dialout plugdev netdev; do
        getent group "$g" >/dev/null 2>&1 && usermod -aG "$g" "$u" || true
    done
fi

# systemd-firstboot wants a TTY we do not have.
systemctl mask systemd-firstboot.service || true
systemctl enable ssh.service || true

echo "bluejay wiring done"
