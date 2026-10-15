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
# The skew-and-blank of milestone 9 is FIXED (DECISIONS 027). It was three
# separate defects in Google's downstream DPU, all measured on device:
#
#   QT_QPA_EGLFS_KMS_ATOMIC=1
#       Required, not optional. On the legacy path the driver rejects every
#       commit ("exynos_crtc_atomic_check: plane-less update is detected") and
#       the CRTC never gets a plane. With atomic the rejection count is exactly
#       0 against a cleared ring buffer and decon_enable fires.
#
#   decon hibernation off
#       The DPU drops into panel self-refresh when the compositor idles
#       (self_refresh_active=1, "DPP #0 (off)") and the panel blanks seconds
#       after the first frame. That was the "blanks after a moment".
#
#   lumen-drm-shim.so
#       The DPP walks rows at (fb width * 4) and IGNORES pitches[0]. Mesa pads
#       our 1080-wide buffer to a 4352 stride, so every row drifted 8 px -- the
#       skew. Proven with a controlled A/B (tools-drm-pitch-ab.c): same pattern,
#       pitch 4320 clean, pitch 4352 sheared. The shim declares the FB pitch/4
#       wide (1088) and the plane still crops to 1080, which is what Android's
#       gralloc does. It also rewrites the fourcc XR24 -> BA24, because the DPP
#       reads the pixel bytes in reverse: with XR24 declared, black came out
#       blue and red cyan (all five solid colours matched that rule). With BA24
#       black is black and white is white.
#
# COLOUR IS FIXED, and the fix is just the three things above. Verified from a
# cold boot with nothing else run first: black background, white text, and the
# #0050ef accent renders blue. The earlier "mixed colours come out wrong" was
# transient hardware state left by the legacy SETCRTC/SETPLANE poking of the
# diagnostic tools, not a property of the pipeline -- the writeback capture had
# already proved the composition was byte-perfect (DECISIONS 028).
#
# HISTORICAL NOTE, kept because it cost a day: the blue accent (#0050ef) rendered The pixels Qt writes are
# ordinary XRGB8888 -- read back out of its own scanout buffer, the tile pixel
# is b0=ef b1=50 b2=00 b3=ff -- and tools-drm-solid.c writing the identical
# layout with the identical declared format, pitch, size and modifier=0 renders
# red/green/blue correctly. So the data and the FB description are not the
# difference; atomic-vs-legacy commits or some plane property (the plane
# reports color-encoding=BT.601 YCbCr) still has to explain it.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root (needs DRM master)"; exit 1; }

ATOMIC=${LUMEN_ATOMIC:-1}

pkill -f "[l]umen-shell-spike" 2>/dev/null
sleep 1
echo 4095 > /sys/class/backlight/panel0-backlight/brightness 2>/dev/null

# keep the DPU out of self-refresh, or the panel blanks after the first frame
HIB=/sys/devices/platform/1c300000.drmdecon/hibernation
[ -w "$HIB" ] && echo 0 > "$HIB" 2>/dev/null

# build once on the phone:  cc -O2 -shared -fPIC -o $SHIM lumen-drm-shim.c -ldl
SHIM=/usr/local/lib/lumen-drm-shim.so
[ -e "$SHIM" ] || SHIM=""

mkdir -p /run/user/0 && chmod 700 /run/user/0
cd "$(dirname "$0")" || exit 1

# Scaling. The panel is 1080x2400 real pixels; at scale 1 the shell's own UI is
# unreadably small and, worse, clients are told they have a 1080-wide logical
# display, so libadwaita lays every app out in its desktop form. Qt renders the
# shell at 2x (logical 540x1200) and we advertise the same scale on the output,
# so apps see 540x1200 dp -- under libadwaita's 600 dp breakpoint, which is what
# gives them their phone layout -- and still render at native resolution.
exec env ${SHIM:+LD_PRELOAD=$SHIM} \
    QT_SCALE_FACTOR=2 \
    QT_IM_MODULE=qtvirtualkeyboard \
    LUMEN_SPIKE_OUTPUT_SCALE=2 \
    __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
    QT_QPA_EGLFS_KMS_ATOMIC="$ATOMIC" \
    XDG_RUNTIME_DIR=/run/user/0 \
    QT_QPA_PLATFORM=eglfs \
    QT_QPA_EGLFS_INTEGRATION=eglfs_kms \
    QT_QPA_EGLFS_HIDECURSOR=1 \
    QT_WAYLAND_HARDWARE_INTEGRATION=shm-emulation-server \
    ./build/lumen-shell-spike "$@"
