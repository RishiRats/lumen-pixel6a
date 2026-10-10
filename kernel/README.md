# kernel/

Pixel 6a (`bluejay`, gs101) kernel: Google's Kleaf tree, branch
`android-gs-bluejay-6.1-android16` (Linux 6.1, GKI `android14-6.1`).

- `manifest-pinned.xml`: exact revisions of every project (from `repo manifest -r`).
  Reproduce with `KERNEL_MANIFEST=pinned scripts/kernel-sync.sh`.
- Halium config fragments and the patch series will live here (Stage 1), never a forked tree.

The phone's stock kernel is `6.1.145-android14-11-gfa1d6308d1fe-ab14691759`, i.e. ACK tag
`android14-6.1-2025-09_r22`. The branch's own `aosp/` is older (6.1.124), and that kernel
panics on the phone because the stock vendor modules need newer KMI symbols
(`vh_sched: Unknown symbol __tracepoint_android_rvh_setscheduler_prio`). So
`local_manifests/aosp-ack.xml` pins `aosp/` to the matching tag; `kernel-sync.sh` applies it.

The tree's default build downloads Google's prebuilt GKI. We build the GKI from source
(`--config=use_source_tree_aosp`) because Halium needs core config changes:

    scripts/build-shell.sh bash -c 'cd /work/kernel-bluejay && ./build_bluejay.sh --config=use_source_tree_aosp --lto=thin --jobs=8'

Test without flashing: `fastboot boot out/bluejay/dist/boot.img` (the 6a's boot.img is
kernel-only, header v4; ramdisk and modules come from vendor_boot). If it fails, read the
crashed boot's kernel log with `adb shell dumpsys dropbox --print SYSTEM_LAST_KMSG`.
