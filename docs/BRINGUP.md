# Stage 1 bring-up runbook

Step-by-step for getting the spare Pixel 6a from stock to "backed up and ready to flash".
Do the steps in order. **You** run every command that writes to the phone. Claude Code prints
these and waits (CLAUDE.md device-safety rules).

Status key: ⬜ to do · ✅ done (tick them in this file as you go).

---

## 0. Build storage — external disk ✅

Halium 16 and the kernel need about 150+ GB on a Linux filesystem. NTFS won't work.

1. Plug the disk **directly into a laptop USB 3 port** (spinning 2.5" drives can drop out on hubs or
   USB 2 ports for lack of power). Identify it, checking the size and model carefully:
   ```bash
   lsblk -o NAME,SIZE,MODEL,TRAN,FSTYPE,LABEL,MOUNTPOINTS
   ```
2. Erase it and set it up. The script only accepts a USB disk whose model you type exactly, then
   formats it ext4, mounts it at `/mnt/lumen`, adds a `nofail` fstab entry and runs a speed test:
   ```bash
   sudo scripts/setup-build-disk.sh /dev/sdX --erase "<MODEL from lsblk>"
   ```
3. Test the build container. Builds use two places (DECISIONS 015): `~/lumen-work` on the laptop
   NVMe (fast, appears as `/work`) and `/mnt/lumen` (bulk, appears as `/bulk`):
   ```bash
   scripts/build-shell.sh bash -c 'df -h /work /bulk'
   ```
   - 2026-10-10: WD Scorpio Blue 250 GB in a USB 2 enclosure set up as `/mnt/lumen` ✅ (about 30 MB/s).

### Host gotcha: `fastboot update` needs a roomy TMPDIR

`fastboot -w update image-*.zip` extracts every logical image (~6.2 GB for bluejay) to a temp dir
**before** flashing. On this Fedora host `/tmp` is tmpfs with a 6085 MB per-user quota, so the flash
dies partway with:

    Zip: unable to write 32768 bytes to file; Disk quota exceeded
    fastboot: error: failed to extract 'boot.img': I/O error

By then `super_empty` has already been written, so the phone won't boot until the flash is redone.
Always point fastboot somewhere with >8 GB free:

```bash
mkdir -p ~/lumen-work/fbtmp
TMPDIR=$HOME/lumen-work/fbtmp fastboot -w update image-bluejay-cp1a.260405.005.zip
```

Checked with `quota -s` and `df -h /tmp /`. 2026-10-14: full flash took 202 s this way.

### Classifying a rescue-boot failure without telnet

The Halium initrd's `scripts/panic/telnet` writes its own progress into the USB **serial string**
(`usb_info()` → `strings/0x409/serialnumber`). The host reads that from sysfs with no root, so it
tells us how far the initrd got even when the IP link never comes up — the failure that cost ~40
power cycles on 2026-10-11 with no data. Run `scripts/rescue-watch.sh [timeout]` during a boot:

| Host sees | Initrd reached |
|---|---|
| no `18d1:*` at all | gadget never bound — died at/before `usb_setup` (no UDC) |
| `18d1:d001`, no serial yet | enumerated, gadget strings not written |
| serial `halium-initrd telnet 192.168.2.15` | bound, script unfinished — stuck in `ifconfig`/`udhcpd`/`telnetd` |
| serial `…ERROR: could not setup USB as usb0 or rndis0` | neither `rndis0` nor `usb0` appeared |
| serial `Halium initrd Debug telnet on port 23 on usb0 …` | device side fully up → failure is **host-side** |

Pair it with `udevadm monitor --udev --subsystem-match=usb` (no root needed; this host has
`kernel.dmesg_restrict=1`, so `dmesg -w` would need sudo).

## 1. Prepare the phone (still stock) ✅

1. The phone stays on **Android 16 `CP1A.260405.005`** (DECISIONS 014). Don't install Android 17
   updates: turn off automatic system updates in Developer options.
   Never downgrade (rule 6: the bootloader anti-rollback counter).
2. Settings → About phone → tap **Build number** 7 times to enable Developer options.
3. Developer options → turn on **OEM unlocking** and **USB debugging**.
   - OEM unlocking needs the phone to have been online once.
   - If it's greyed out, the phone may be a carrier model (e.g. Verizon) that can't be
     unlocked. **Stop here and tell Claude.**
4. Plug it in, accept the USB debugging prompt, then run:
   ```bash
   scripts/device-info.sh
   ```
   Expect `device: bluejay` and `flash locked: 1`, and note the **build id**: step 3 needs the
   matching factory image. Then `adb reboot bootloader` and run the script again; it should show
   `unlock ability: 1`.
   - 2026-10-10: unlock ability 1 ✅ (checked on Android 17). Now Android 16 `CP1A.260405.005`,
     bootloader `bluejay-16.4-14548185`, locked/green.

## 2. Unlock the bootloader ✅ — wipes the phone

```bash
adb reboot bootloader
fastboot flashing unlock      # confirm on the phone with the volume keys + power
```
The phone wipes and reboots. Skip through setup (no Google account needed), then turn
Developer options and USB debugging back on. Check `scripts/device-info.sh`: it should now show
`flash locked: 0` and `verified boot: orange`.

## 3. Temporary root (Magisk, nothing flashed) ✅

The device-unique partitions are only readable as root. We **boot** a rooted image once rather
than flashing it (rule 5), so the phone goes back to unrooted on the next reboot.

1. Download the factory image for **exactly the build id** from step 1 (`CP1A.260405.005`)
   (developers.google.com/android/images → "bluejay"). Unzip it and the inner `image-bluejay-*.zip`,
   and take `boot.img`.
   - The 6a launched with Android 12, so the ramdisk is in `boot.img` (no `init_boot`). Magisk's
     home screen confirms this with "Ramdisk: Yes".
2. Install the Magisk app from its official GitHub releases (topjohnwu/Magisk). Record the
   version you used here: `Magisk v30.7` (APK sha256 `e0d32d21…ebd5`).
3. Copy `boot.img` to the phone, then Magisk → Install → *Select and Patch a File* → `boot.img`.
   Pull the result back:
   ```bash
   adb push boot.img /sdcard/Download/
   # ... patch in the Magisk app ...
   adb pull /sdcard/Download/magisk_patched-*.img ./magisk_patched.img
   ```
4. Boot it temporarily:
   ```bash
   adb reboot bootloader
   fastboot boot magisk_patched.img
   ```
   - 2026-10-10: `fastboot boot` works on the 6a bootloader (16.4) ✅
   - If the bootloader rejects `fastboot boot`, **stop and tell Claude.** The fallback is
     flashing the patched image to the boot slot, which can be restored from the factory image,
     but it's a flash and needs its own decision.
5. Once Android is up, run `adb shell su -c id` and approve the Magisk prompt on the phone.
   Expect `uid=0(root)`.
   - The prompt only shows for about 10 s and defaults to **deny**, and Magisk then remembers the
     deny for "Shell". If `su` says `Permission denied` straight away, re-enable Shell in Magisk →
     Superuser, and set Settings → Superuser access → "Apps and ADB".

## 4. Back up the partitions ✅ — before ANY flash

```bash
scripts/backup-device-partitions.sh
```
This dumps every partition except `super`/`userdata` (both restorable from the factory image).
It verifies each one by SHA-256 against the phone and writes to `~/lumen-backups/<serial>-<time>/`.
Then:
- copy that folder to the SSD **and** one more place (cloud storage you trust, or a USB stick).
  It contains the IMEI, so keep it private.
- record the backup location and date here: 2026-10-10, 50 partitions (937 MB), SHA-256 verified:
  `~/lumen-backups/REDACTED-SERIAL-20261010-140705` and `/mnt/lumen/backups/` (same name). Third copy: ⬜

Reboot the phone normally afterwards. Root is gone, because nothing was flashed.

## 5. Next (Claude Code drives, inside the container)

- Fetch the bluejay kernel source for the exact Android 16 build and build it unmodified (Kleaf).
  Then add the Halium-required config fragments in `kernel/`.
- `fastboot boot` the stock-built kernel first to prove the toolchain, before any Halium changes.
- Halium 16 tree on the SSD (`repo init` from `halium-16.0`), pending the Droidian answer
  (CLAUDE.md §7).
