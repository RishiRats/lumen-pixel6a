# rootfs/patches/libhybris/

Patches against Droidian's libhybris, branch `feature/next/lindroid-drm`,
base commit **91f805b** (the commit ravindu644's Mali guide also builds from).

Build them into a **separate prefix**, never over the system copy: libhybris
carries audio, Bluetooth and the modem on this phone (DECISIONS 048, 053, 055),
so a bad build takes the phone's calls down with it. The test loads the result
with `LD_LIBRARY_PATH=/opt/lumen-hybris/lib`.

    ./configure --prefix=/opt/lumen-hybris --enable-arch=arm64 --enable-wayland \
                --enable-mali-quirks --with-android-headers=/usr/include/android
    make -j8 && make install

`--enable-mali-quirks` is off in Droidian's shipped build. It only kills the
driver's `mali-hist-dump` thread (hooks.c), and on bluejay it changes nothing,
but it costs nothing either.

Two environment variables matter at runtime and are easy to lose:

    HYBRIS_LD_LIBRARY_PATH=/android/vendor/lib64:/android/system/lib64:/android/odm/lib64

because a self-built libhybris defaults to `/vendor/lib64:/system/lib64`, with
no `/android` prefix, and the blob's libc++ then goes missing
(`cannot locate symbol _ZNSt3__113__hash_memoryEPKvm`); and `EGL_PLATFORM=null`
for a windowless probe.

## 0001-never-hand-out-pthread-key-0.patch

Ours. Bionic treats pthread key 0 as "never created" and hybris's
`getspecific` hook copies that, returning NULL for key 0 — but glibc hands key
0 to the first caller in the process, which in a bare EGL client is the Mali
driver. Its per-thread state then reads back NULL for ever. Hooks
`pthread_key_create` and parks key 0.

**It is not sufficient on its own**: `glLinkProgram` still aborts with
`free(): invalid pointer` (DECISIONS 067). Keep it anyway — the reasoning is
sound and the same bug is documented upstream — but the remaining fault is the
TLS one described in 067.
