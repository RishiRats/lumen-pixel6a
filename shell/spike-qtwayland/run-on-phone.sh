#!/bin/sh
# Run the Lumen tile-UI shell on the Pixel 6a's own panel, with no Android
# container, no libhybris and no hwcomposer: Qt -> DRM/KMS -> exynos-drm.
#
# Copy this repo's shell/spike-qtwayland to the phone, build it there
# (cmake -S . -B build -G Ninja && cmake --build build -j8  -- ~7s on the 6a),
# then run this as root.
#
# Why each variable is needed (all measured on device, 2026-10-15):
#
#   __EGL_VENDOR_LIBRARY_FILENAMES=.../50_mesa.json
#       Droidian ships TWO glvnd EGL vendors and libhybris sorts first
#       (10_libhybris.json). Through hybris, Qt tries to load Android's bionic,
#       prints "library libc.so not found" and segfaults when the Android
#       container is not running. Pinning Mesa avoids hybris entirely.
#
#   QT_WAYLAND_HARDWARE_INTEGRATION=shm-emulation-server
#       main.cpp defaults this to linux-dmabuf-unstable-v1, which LLVMpipe
#       cannot do; the compositor then segfaults. shm uses software buffer
#       sharing. (The "no EGL_WL_bind_wayland_display" warning is harmless.)
#
#   QT_QPA_EGLFS_HIDECURSOR=1
#       otherwise: "Failed to move cursor on screen DSI1: -14".
#
# KNOWN ISSUE: the image appears briefly and the panel then blanks, and what is
# visible is skewed. dmesg shows
#     [drm] exynos_crtc_atomic_check: plane-less update is detected, mask=0
# Google's downstream DPU driver expects a display stack that keeps submitting
# atomic commits WITH planes (what hwcomposer does). A one-shot KMS client --
# modetest included, so this is not a Qt bug -- paints once and the panel drops.
# Fixing this properly most likely needs the vendor display HAL via libhybris.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root (needs DRM master)"; exit 1; }

pkill -f "[l]umen-shell-spike" 2>/dev/null
sleep 1
echo 4095 > /sys/class/backlight/panel0-backlight/brightness 2>/dev/null
mkdir -p /run/user/0 && chmod 700 /run/user/0
cd "$(dirname "$0")" || exit 1

exec env \
    __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
    XDG_RUNTIME_DIR=/run/user/0 \
    QT_QPA_PLATFORM=eglfs \
    QT_QPA_EGLFS_INTEGRATION=eglfs_kms \
    QT_QPA_EGLFS_HIDECURSOR=1 \
    QT_WAYLAND_HARDWARE_INTEGRATION=shm-emulation-server \
    ./build/lumen-shell-spike "$@"
