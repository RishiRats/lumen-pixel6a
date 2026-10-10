# Stage 1 bring-up runbook

Step-by-step for getting the spare Pixel 6a from stock to "backed up and ready to flash".
Do the steps in order. **You** run every command that writes to the phone. Claude Code prints
these and waits (CLAUDE.md device-safety rules).

Status key: ⬜ to do · ✅ done (tick them in this file as you go).

---

## 0. Build storage — external SSD ⬜

Halium 16 and the kernel need about 150+ GB on a Linux filesystem. NTFS won't work.

1. Plug in the SSD and identify it. **Check the size and model carefully: formatting the wrong
   disk destroys it.**
   ```bash
   lsblk -o NAME,SIZE,MODEL,FSTYPE,MOUNTPOINTS
   ```
2. Format it as ext4. Replace `sdX` with the SSD; this erases it.
   ```bash
   sudo mkfs.ext4 -L lumen /dev/sdX1
   ```
   (If the SSD has no partition yet, create one first: `sudo parted /dev/sdX -- mklabel gpt mkpart lumen ext4 1MiB 100%`.)
3. Mount it and make it yours:
   ```bash
   sudo mkdir -p /mnt/lumen && sudo mount LABEL=lumen /mnt/lumen && sudo chown "$USER": /mnt/lumen
   ```
   For a permanent mount, add `LABEL=lumen /mnt/lumen ext4 defaults,noatime,nofail 0 2` to `/etc/fstab`.
4. Test the build container:
   ```bash
   LUMEN_WORK=/mnt/lumen scripts/build-shell.sh repo --version
   ```

## 1. Prepare the phone (still stock) ⬜

1. Update to the **latest Android 16** via Settings → System → Software updates.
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
   Expect `device: bluejay`, `flash locked: 1`, `OEM unlock allowed: 1`. Note the **build id**,
   because step 3 needs the matching factory image.

## 2. Unlock the bootloader ⬜ — wipes the phone

```bash
adb reboot bootloader
fastboot flashing unlock      # confirm on the phone with the volume keys + power
```
The phone wipes and reboots. Skip through setup (no Google account needed), then turn
Developer options and USB debugging back on. Check `scripts/device-info.sh`: it should now show
`flash locked: 0` and `verified boot: orange`.

## 3. Temporary root (Magisk, nothing flashed) ⬜

The device-unique partitions are only readable as root. We **boot** a rooted image once rather
than flashing it (rule 5), so the phone goes back to unrooted on the next reboot.

1. Download the factory image for **exactly the build id** from step 1
   (developers.google.com/android/images → "bluejay"). Unzip it and the inner `image-bluejay-*.zip`,
   and take `boot.img`.
   - The 6a launched with Android 12, so the ramdisk is in `boot.img` (no `init_boot`). Magisk's
     home screen confirms this with "Ramdisk: Yes".
2. Install the Magisk app from its official GitHub releases (topjohnwu/Magisk). Record the
   version you used here: `Magisk ______`.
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
   - If the bootloader rejects `fastboot boot`, **stop and tell Claude.** The fallback is
     flashing the patched image to the boot slot, which can be restored from the factory image,
     but it's a flash and needs its own decision.
5. Once Android is up, run `adb shell su -c id` and approve the Magisk prompt on the phone.
   Expect `uid=0(root)`.

## 4. Back up the partitions ⬜ — before ANY flash

```bash
scripts/backup-device-partitions.sh
```
This dumps every partition except `super`/`userdata` (both restorable from the factory image).
It verifies each one by SHA-256 against the phone and writes to `~/lumen-backups/<serial>-<time>/`.
Then:
- copy that folder to the SSD **and** one more place (cloud storage you trust, or a USB stick).
  It contains the IMEI, so keep it private.
- record the backup location and date here: `______`

Reboot the phone normally afterwards. Root is gone, because nothing was flashed.

## 5. Next (Claude Code drives, inside the container)

- Fetch the bluejay kernel source for the exact Android 16 build and build it unmodified (Kleaf).
  Then add the Halium-required config fragments in `kernel/`.
- `fastboot boot` the stock-built kernel first to prove the toolchain, before any Halium changes.
- Halium 16 tree on the SSD (`repo init` from `halium-16.0`), pending the Droidian answer
  (CLAUDE.md §7).
