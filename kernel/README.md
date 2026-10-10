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

## ⚠️ Always stamp boot.img with stock's patch level first

Kleaf stamps our `boot.img` AVB footer with `security_patch 2027-03-05`; stock is
`2026-04-05`. Booting it (even via `fastboot boot`) lets KeyMint **upgrade the disk
encryption keys** to the newer level. The next stock boot can't unlock userdata and lands in
recovery ("Cannot load Android system"), and only a factory reset fixes it. **This, not Rescue
Party, caused all three resets on 2026-10-10.** Before booting any kernel:

    scripts/kernel-bootimg.sh out/bluejay/dist/boot.img ~/lumen-work/factory/stock-img/boot.img boot-safe.img

Verified 2026-10-10: stamped kernel booted (313/313 modules), then stock booted normally after it.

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
- 6.1.145 `--notrim`: same 256/313. **Real cause:** `CONFIG_MODULE_SIG_PROTECT=y`. A
  self-built GKI only accepts GKI modules signed with *its own* build key. On the 6a the GKI
  modules (`cfg80211`, `bluetooth`, `nfc`, `usbnet`, `ppp_*`, `can_*`, …) live in
  **`vendor_dlkm`** (no `system_dlkm` partition: the phone launched with Android 12), so
  Wi-Fi/BT/NFC and the drivers that depend on them never load. **`fastboot boot` alone can't
  test a source-built GKI.**
- 6.1.145 + our `vendor_dlkm` (built by `scripts/make-vendor-dlkm.sh`, flashed with vbmeta
  flags=3): **hung before USB came up**, so no adb. Log lost, because the restore used `-w` and
  the next boot went through recovery (`reboot,factory_reset`), overwriting pstore. Leading
  theory: first-stage modules in `vendor_boot` are still Google's build, and our
  `vendor_dlkm` modules depend on them (CRC/symbol mismatch across trees). Next attempt
  should also build `vendor_boot` from our tree (dist `initramfs.img` = our first-stage
  modules).

- **6.1.145 + `MODULE_SIG_PROTECT` off (`kernel/lumen_test_defconfig`) ✅, 2026-10-10:**
  `fastboot boot` only, nothing flashed. **313/313 stock modules load**. Wi-Fi scans
  (6 networks), Bluetooth on, NFC on, 36/36 sensors, display/touch fine, modem firmware up, no
  HAL crashes. This is the baseline: our kernel + Google's untouched modules. Build with
  `scripts/kernel-build.sh`.
- **`kernel/lumen_defconfig` (systemd/Halium options, from LuneOS + SIG_PROTECT off) ✅,
  2026-10-10:** `fastboot boot`; config live (`DEVTMPFS`, `FHANDLE`, `PID_NS`, `AUTOFS`, `VT`,
  `PPP`, `/dev/ppp`). **304 modules:** the 6 made built-in, plus `l2tp_ppp`, `ppp_mppe`, `pptp`
  (VPN add-ons that depend on the now-built-in PPP/L2TP core) don't load. Everything else does:
  Wi-Fi (6 networks), BT, 36/36 sensors, 0 HAL crashes. Stock booted normally afterwards.
  `uname` shows `-maybe-dirty` (cosmetic, scmversion).

## VPN and mobile data (checked 2026-10-10)
- **Built in and working:** WireGuard (`WIREGUARD=y`), OpenVPN (`TUN=y`), IPsec/IKEv2
  (`XFRM_USER`, `INET[6]_ESP`, `XFRM_INTERFACE`, `NET_KEY`), L2TP core, PPP, PPPoE, policy
  routing (`IP_ADVANCED_ROUTER`, `FIB_RULES`) for per-app/kill-switch VPN routing.
- **`pptp`, `ppp_mppe`, `l2tp_ppp`:** Android's loader skips them (stock `modules.dep` lists
  the now-built-in `ppp_generic` as a dependency). Making them built-in would also force
  `libarc4` built-in, which stock `mac80211` loads as a module, so that's too risky. **Plan: the
  Debian rootfs ships our own builds** (from `//aosp:kernel_aarch64`, same kernel, correct
  deps: `pptp`/`l2tp_ppp` none, `ppp_mppe` → `libarc4`) in `/lib/modules/$(uname -r)/` with
  `depmod`, loaded by Debian's modprobe. PPTP is cryptographically broken; L2TP needs IPsec.
- **Mobile data:** the modem drivers load on our kernel (`cpif`, `shm_ipc`, `google_modemctl`,
  `sbb_mux`, `exynos_dit`). The data path is the Android radio HAL in the Halium container plus
  oFono on the Linux side (Stage 2, needs a SIM).
- **Firewall gap:** `NF_TABLES` is **off** in GKI, but SECURITY.md plans nftables. iptables
  (xtables) is available. `NF_TABLES` likely changes `struct net` (KMI-poison risk) → test it
  alone, or use iptables-nft-less legacy iptables. Stage 3 decision.
- Prior art compared: the maintainer's NetHunter kernel (same 6.1.145, on LineageOS 23.2) kept
  `MODULE_SIG_PROTECT=y` and flashed `boot` + `dtbo` + `vendor_dlkm` from one build. Our
  vendor_dlkm-only attempt (stock `dtbo`) hung, so if we ever ship our own modules, flash
  `dtbo` with them.

### Flashing notes
- `fastboot` 37's `--disable-verity --disable-verification` failed on bluejay's vbmeta
  (`Failed to find AVB_MAGIC at offset: 0`). Instead, patch the flags field directly
  (bytes 120–123, big-endian u32 → `3`) and flash it normally.
- `vendor_dlkm` is a logical partition in `super`: flash it from fastbootd
  (`fastboot reboot fastboot`).
- `fastboot -w` from the bootloader only erases (`File system type raw not supported`).
  That's fine, but the next boot formats data through recovery.
- **To keep a hung boot's log:** force the bootloader (hold power + vol-down ~30 s), restore
  the stock images **without `-w`**, boot stock, then
  `adb shell dumpsys dropbox --print SYSTEM_LAST_KMSG`.
- Restore to stock: flash the stock `vbmeta`, `boot`, and (in fastbootd) `vendor_dlkm` from the
  factory image (`~/lumen-work/factory/stock-img/`).

## Stage 1 USB bring-up status (2026-10-10 night)

**Established by logs:** our kernel + the Halium initrd boot to the rescue shell: all vendor_boot
modules load by 2.7 s, userdata is found, `exynos-dwc3` switches to device mode, and the host
enumerated `18d1:d001` ("Halium initrd") with an NCM link in several runs (19:36, 20:13, 20:54).
`boot-dbg4.img` (rescue shell, `lumen.reboot_after=90`) worked each time it was tried before ~21:00.

**Not established:** why the same images stopped enumerating later (a control run of dbg4 itself failed
at 21:25). A loose USB-C cable was found around 21:30 and may explain some failures. No log was ever
captured from a failing run, so "hang inside the phone" vs "USB link not coming up" is unproven.

**Tried without effect:** UDC re-bind loop (made it worse), early-opened sysrq fds, `b_sess` 0→1
restart, `panic=5`, `hung_task_panic=1`. A held power button is a hard reset and wipes pstore, so the
failing boot's log is lost every time.

**Next:** (1) re-run the *original* dbg4 recipe with a known-good cable and port to see whether it still
works at all; (2) capture a log from a failing boot via a warm reboot (needs the watchdog armed, not
verified); (3) only then change the ramdisk again.

**Process note:** never start a device test from an automated wait-for-fastboot loop: it races the
user's button press (the phone booted with buttons still held and was forced back to fastboot).

## RESOLVED (2026-10-10 22:18): it was wedged USB state, not a boot hang

A cold boot (full power-off ~30 s, then power+voldown straight to fastboot) fixed it: the
*unchanged* `boot-dbg4.img` brought the rescue shell up in 16 s (`18d1:d001`, DHCP, UDC
configured). The same image had failed repeatedly since ~21:00.

**Cause:** after flash/crash cycles the Tensor USB-C controller gets left in a state that a
`fastboot boot` does not reset; only a real power-off clears it. Every "no rescue USB" failure
after ~21:00 was this, NOT a kernel hang. The kernel and ramdisk were fine throughout.

**Implication:** the real Lumen boot (`boot-run.img`) was likely never given a clean USB bring-up
(it ran right after flashing). **Retest procedure: always cold-boot the phone before a USB test.**
The b_sess 0->1 restart (commit 89d037d) stays as a belt-and-braces measure; the re-bind loop was
correctly reverted.

## REGRESSION (2026-10-10 ~22:30-23:06): dbg4 stopped enumerating after the full Lumen flash

Resumed the interrupted flash (OOM-killed mid-run earlier): `vbmeta-verity-off.img` ->
`boot-run.img` (boot_a) -> `erase metadata` -> `userdata-sparse.img`. **All flashed cleanly, first
try** (userdata ~117 s, no retries). Device-unique partitions and bootloader untouched and intact
throughout (`version-bootloader bluejay-16.4-14548185`, unlocked, slot a).

**Symptom:** after this flash, `boot-run.img` cold-boots to a **dark** Google logo and never
enumerates USB. Fell back to `boot-dbg4.img` (the image that worked at 22:18) and **it no longer
enumerates `18d1:d001` either**, under every variation tried:
- real cold boot (full power-off ~30 s) -- still dead
- `fastboot erase userdata` + `erase metadata`, then boot dbg4 -- still dead
- minimal fastboot churn (single `fastboot boot`, no getvar/erase first) -- still dead
- cable unplug/replug after the kernel is up -- still dead

**Ruled out this session:**
- *Cable/port* -- flashed 3.9 GB userdata + dozens of fastboot commands over the same cable/port;
  fastboot USB is solid. Not a physical-link problem.
- *Our rootfs / userdata* -- erased, dbg4 still dead. Not userdata.
- *Fastboot churn re-wedging the controller* -- single-command boot still dead.
- *Controller wedge* -- survived genuine cold boots (the 22:18 fix does not help now).

**New clue:** the minimal-churn `fastboot boot` showed a **white** Google splash; every failing
attempt before (churned boots, and `boot-run`) showed a **dark** Google screen. White = normal
kernel handoff; dark = stalled/early-fail. Boot *path* differs but USB is absent either way --
the screen colour tracks the boot procedure, NOT whether USB comes up.

**vbmeta ruled out too:** restored STOCK vbmeta (`~/lumen-work/factory/stock-img/vbmeta.img`,
confirmed different from the verity-off one), cold-boot, single `fastboot boot boot-dbg4.img` --
still no `d001`. So vbmeta is not it. `fastboot format userdata`/`metadata` is unavailable (both
partitions report type `raw`, no FS for the bootloader to format).

### PROVEN (2026-10-10 ~23:17): it IS a hang inside the phone, not a USB-link problem

Captured host `dmesg` across two dbg4 boot attempts (23:17 and 23:26), on a second cable, with
stock vbmeta. Each time the host logged the phone enumerating **perfectly** in fastboot:

```
usb 8-1: New USB device found, idVendor=18d1, idProduct=4ee0   <- 4ee0 = fastboot
usb 8-1: Product: Pixel 6a  Manufacturer: Google  SerialNumber: REDACTED-SERIAL
usb 8-1: USB disconnect        <- the instant `fastboot boot` handed off to dbg4
```

After the disconnect (dbg4 taking over): **total silence -- no `18d1:d001` (the Halium-initrd
NCM gadget), no failed enumeration, nothing**, for the full 40-45 s watch, both times.

**This settles the README's open question** ("'hang inside the phone' vs 'USB link not coming up'
is unproven"): the USB link / cable / host / xHCI are flawless (fastboot `4ee0` enumerates every
time); dbg4's kernel **hangs before it ever configures the USB gadget**. Device-side, confirmed
twice with a host log.

dbg4 has been intermittent all evening (worked 19:36/20:13/20:54/22:18; failed 21:25 and every
attempt after ~22:40 despite cold boots, 2 cables, both vbmetas, all userdata states). The 22:18
cold-boot "fix" no longer helps -- so whatever shifted, it is now a reliable early-boot hang, not
the earlier wedged-controller intermittency.

### reboot_after capture FAILED -- the hang is a hard lock, not a soft wait (2026-10-10 ~23:40)

Tried the documented pstore capture: flashed STOCK `boot.img` to `boot_a` (so a warm reboot lands
in a readable OS), then `fastboot boot boot-dbg4.img` (cmdline confirmed via strings:
`lumen.shell lumen.reboot_after=90 loglevel=7 printk.devkmsg=on`). Let it sit **untouched**.

**The 90 s timer never fired.** Phone stayed on the white Google logo past 3 min; no self-reboot,
no re-enumeration (watched USB presence for 170 s: no change). `lumen.reboot_after` is a backgrounded
`( sleep 90; echo c > sysrq-trigger )` in userspace -- for it to never fire, the hang must **freeze
the scheduler itself**: a vendor-module **probe deadlocking with IRQs/scheduling stopped**, at or
before the point the init-top timer would run. A soft wait would have let it fire.

**Conclusion:** the earlier `reboot_after` capture plan is DEAD for this failure (a hard lock also
kills the software path). Diagnosis refined from "device-side hang before USB" to **a hard lock in
an early vendor-module probe** (before the USB gadget modules load, which is why USB never appears
and why pstore-via-warm-reboot can't catch it).

**Real next step (BUILD, next session) -- bisect the module load, don't chase logs:**
rebuild a dbg boot image whose cmdline carries `modprobe.blacklist=<suspects>` (or a trimmed
`modules.load`) and binary-search the vendor_boot module set. Each boot is a 1-bit result: reaches
`18d1:d001` = culprit not in the skipped set; hangs = it is. ~log2(N) boots finds it, no serial
needed. NOTE: `fastboot boot` can't append cmdline, so each test needs a repacked boot.img
(mkbootimg --kernel Image.lz4 --ramdisk lumen-initrd.img --cmdline "..." + avbtool footer via
`scripts/kernel-bootimg.sh`). The only alternative for an actual register-level log is the Tensor
debug UART (hardware serial).

**Open puzzle:** the dbg4 kernel Image and the device's vendor_boot modules are UNCHANGED since the
19:36-22:18 working runs, yet it now hard-locks every time. Either a marginal/thermal/hardware state
or a boot-time race that tipped from intermittent to reliable. The module bisect should still localize
it even if the trigger is environmental.

**Device left in (recoverable):** `boot_a` = STOCK boot, `vbmeta_a` = STOCK vbmeta, stock
system/vendor intact -> **a normal power-on boots stock Android** (setup wizard; `userdata`+`metadata`
wiped/raw). `userdata-sparse.img` + all `boot-*.img` variants still on disk under
`~/lumen-work/out/lumen-boot/`.
