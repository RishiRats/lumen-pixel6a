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

## Test-boot procedure (learned the hard way, 2026-10-10)

A test kernel that breaks a service makes Android crash-loop it. Android's **Rescue Party**
then reboots into recovery ("Cannot load Android system… factory data reset"), and that state
lives in `userdata`, so even the stock kernel kept landing there until a factory reset.
To avoid it:
1. On stock, first save a baseline: `adb shell cat /proc/modules | awk '{print $1}' | sort`
   (stock loads **313** modules).
2. Turn off things the test kernel may break (e.g. `cmd wifi set-wifi-enabled disabled`)
   **while on stock**. Never change settings while running a test kernel.
3. `fastboot boot` the test kernel, collect `/proc/modules`, `logcat -b kernel` and `uname -r`
   within a minute or two, then `adb reboot` straight back to stock.
4. Compare module lists. Missing modules = KMI/symbol problems.

History:
- 6.1.124 (branch default): panic at 10 s, `vh_sched: Unknown symbol` → pinned `aosp/` to the
  phone's tag.
- 6.1.145, trimmed GKI: boots Android, but only 256/313 modules load (no Wi-Fi). Wi-Fi HAL
  crash-looped → Rescue Party → factory reset needed. Suspected cause: `trim` drops exports
  that the phone's newer stock modules need → trying `--notrim`.
