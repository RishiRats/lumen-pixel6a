# Debug log — Stage 1 initrd hang

One entry per boot. Hypothesis, change and expected result are written **before** the boot
(session rule 6). Stop and rethink after two failures on one theory.

Instrument: `scripts/rescue-watch.sh` reads the initrd's progress out of the USB **serial string**
(see `docs/BRINGUP.md` → "Classifying a rescue-boot failure without telnet"). Used instead of
`dmesg -w` because this host has `kernel.dmesg_restrict=1` and `dmesg` would need sudo.

---

## Boot 1 — 2026-10-14 21:45 — dbg4 baseline, attempt 1/5

- **Hypothesis:** the untouched pre-10-11 rescue image (`boot-dbg4.img`, Oct 10 19:34) still brings
  up the NCM gadget + telnetd. If it does, one of the 10-11 initrd edits broke the rescue; if it
  does not, the problem is environmental.
- **Change:** none (that is the point). `fastboot boot ~/lumen-work/out/lumen-boot/boot-dbg4.img`.
- **Expected:** `18d1:d001` within ~20 s, serial string reaching "Debug telnet on port 23".
- **Result:** **STAGE 0/4.** Nothing enumerated in 75 s. No `18d1:*`, no fastboot, no adb, no USB
  net interface. Phone sat on the static Google logo. `fastboot boot` itself returned OKAY in 1.75 s.
- **Confound — this invalidates the A/B as written:** the phone had just been factory-flashed back
  to Android 16 (DECISIONS 019), so dbg4 was *not* running in the environment it last succeeded in:
  `vbmeta` was stock (verity **on**, we normally flash a flags=3 verity-off vbmeta), `userdata` was
  stock-formatted and encrypted instead of holding the Lumen Debian rootfs, and `metadata` was raw
  instead of ext4. So "dbg4 failed" cannot yet be read as "environmental" per handover §5.
- **Conclusion:** do not count this as a baseline data point. Restore the three partitions dbg4
  last succeeded against, then re-run boots 1-5 for real.

## Boot 2 — pending — dbg4 baseline, attempt 1/5 (re-run in the restored environment)

- **Hypothesis:** with verity-off vbmeta, the Lumen rootfs on userdata and ext4 metadata restored,
  dbg4 comes up as it did repeatedly on 10-10.
- **Change:** flash `vbmeta` (verity-off, flags byte 0x03 at offset 123 — verified against stock),
  `metadata` (fresh 16 MiB ext4, built on host so no rescue shell is needed), `userdata`
  (`userdata-sparse.img`, the Oct 10 Debian rootfs). No initrd change (session rule 1).
- **Expected:** `18d1:d001` within ~20 s; serial reaching "Debug telnet on port 23 on usb0".
- **Result:** **STAGE 0/4 again.** `vbmeta` (verity-off), `metadata` (16 MiB ext4) and `userdata`
  (3.7 GB sparse, 145 s, rc=0) all flashed clean; `fastboot boot` returned OKAY; nothing enumerated
  in 75 s; phone on the static Google logo.
- **Conclusions (two failures on this theory -> stop booting dbg4):**
  1. The 10-11 initrd edits are **not** the cause: dbg4 predates them and fails identically.
  2. "Environmental" in handover §5's sense is also wrong: the same cable/port enumerate fastboot
     reliably seconds before each attempt, and `fastboot boot` transfers 64 MiB without error.
  3. STAGE 0 = the gadget never binds, so the stall is **earlier than anything the rescue shell can
     report**. All of 10-11's instrumentation sits downstream of this point. The ~50% rescue
     flakiness we chased may always have been this same failure.

## Boot 3 — pending — discriminator: is the phone or our boot image at fault?

- **Hypothesis:** the phone, cable, host and USB path are healthy, and the failure is in our boot
  image (kernel + initrd) or in how it meets the restored stock `vendor_boot`/`dtbo`.
- **Change:** boot the **stock** `boot.img` (`~/lumen-work/factory/stock-img/boot.img`) instead of
  ours. Nothing else differs.
- **Expected:** if stock Android boots and adb appears -> phone/cable/host are fine, and the problem
  is ours alone. If stock *also* hangs on the Google logo -> the phone itself is in a bad state
  after the factory flash and no amount of initrd work will help.
- **Bonus:** a booted Android gives back `adb reboot bootloader`, i.e. a **warm** reboot path, and a
  chance to read `/sys/fs/pstore/` for the failing boot's console log.
- **Result:** _(to fill in)_


---

## 2026-10-14/15 session — instrument rebuilt, hang localised

### What was wrong with the old approach
* The rescue NCM gadget enumerated on **3 of 14** boots tonight. It is not a usable
  instrument. Worse, a run of 3 consecutive successes on one image early on led me to blame
  images that were in fact identical to it (one pair differed by **3 bytes** of cpio mtime), and
  I burned ~7 of the maintainer's cold boots on that false lead. **Never conclude "image X is
  the variable" from this channel without re-running the control in the same session.**
* `cpio -id` **stops at the first `TRAILER!!!`**, so extracting a 2-member ramdisk silently
  yields only the prebuilt half -- no `ncm.usb0`, no `scripts/halium` Lumen patches. Images
  built from such a tree ask for RNDIS, which GKI does not have, so the gadget never binds.
  Decode members with `zlib.decompressobj(47)` + `unused_data`, then `cpio -idmu` each.

### The working instrument (use this from now on)
`userdata` must hold **Android's** filesystem (`fastboot -w`), so stock Android boots and adb
works. Then:
1. `adb reboot bootloader` (no physical button needed)
2. `fastboot boot <test image>`
3. the boot hangs; a panic or the SoC watchdog resets it **warm**, so ramoops survives
4. Android boots, files the previous boot's console log, and
   `adb shell dumpsys dropbox --print SYSTEM_LAST_KMSG` returns it (shell can read this;
   `/sys/fs/pstore` is root-only)
This produced the first kernel log of a failing Lumen boot in the project (2,935 lines).

### Facts established (all from logs, not inference)
* **Our kernel is healthy.** With no generic ramdisk it boots stock Android in 22 s,
  `uname -r = 6.1.145-android14-11-maybe-dirty`, **304 modules**, and adb works over USB -- which
  means `dwc3`/UDC/configfs gadget all work on our kernel. Earlier claims that our kernel breaks
  USB or hangs in early init are **withdrawn**.
* **Our kernel unpacks and runs the Halium initramfs**: `rdinit=` script executed at **0.45 s**.
* **`/init`'s early path is fine.** A step-by-step replay reached the end in **0.745 s**:
  sysfs/devpts/run mounts rc=0, conf + `scripts/functions` sourced, `run_scripts init-top`
  returned in 180 ms, `load_modules` returned. So `init-top` **does** run.
* **The stall is inside `mountroot` (`scripts/halium:453`), after module loading.** Evidence: a
  replay that called `mountroot` never came back, and the **hardware watchdog did not fire** --
  the watchdog driver is a vendor module, so modules had loaded and were petting it.
* **Background timers do not work for this hang.** `lumen.reboot_after` (initrd's own),
  `lumen.dump` in `init-top`, and `lumen.dump` in `/init` all failed to fire. The one panic that
  did land came from an **explicit foreground** `echo c > /proc/sysrq-trigger`, and even that did
  not complete -- `bootreason` was `watchdog,apc,early`, i.e. the panic path hung and the
  hardware watchdog did the reset.
* The bootloader log (also in `SYSTEM_LAST_KMSG`) shows `HASH_MISMATCH` on vbmeta -- expected,
  that is our hand-patched flags=3 verity-off vbmeta. Harmless while unlocked.

### Next step
Bisect **inside** `mountroot` with foreground markers and an explicit panic after each phase
(pre_mountroot, module load, userdata wait, fsck, mount, Android-image setup). Do not rely on a
background timer. Note the conflict to resolve first: reproducing the real hang wants the Lumen
rootfs on `userdata`, but the log channel needs Android bootable there. The fix is the standard
Droidian/Halium layout -- keep Android's `userdata` and put the Debian rootfs on it as a
**`rootfs.img` mounted loopback** -- which keeps both.

### Late-session results (2026-10-15 00:00-01:00)

* **A panic cannot reboot this phone.** The log shows `Rebooting in 5 seconds..` then
  `Reboot failed -- System halted`; the SoC watchdog finishes the job ~90 s later, which is why
  `bootreason` is almost always `watchdog,apc,early`. Ramoops survives that path.
* **A forced power+vol-down reset wipes DRAM** (no `SYSTEM_LAST_KMSG` afterwards). Only
  panic/watchdog resets preserve the log. So never force-reset a boot whose log you want.
* **Background timers in the initramfs DO work**: a self-test fired at 20.46 s while the
  foreground blocked in `sleep 600`. Earlier "timer never fired" results were therefore not
  instrument failures - but see below, they were measuring the wrong thing anyway.
* `dumpsys dropbox --print SYSTEM_LAST_KMSG` prints **every** stored entry concatenated. Find the
  one you want by its `rdinit=`/cmdline line or its `YYYY-MM-DD HH:MM:SS` header, or you will read
  an older boot's log and draw the wrong conclusion (this happened once tonight).
* **`mountroot` completes in 2.9 s** on our kernel. A full replay (mounts -> conf -> `init-top` ->
  `load_modules` -> `. /scripts/local` -> `. /scripts/halium` -> `mount_top` -> `mount_premount` ->
  `mountroot`) reached `J-MOUNTROOT-RETURNED` at 2.907 s and `99-survived` at 2.908 s.
  **Caveat: `userdata` held Android's filesystem for this test**, so there was no Lumen rootfs to
  fsck/resize/mount and no Android-container setup. The heavy path is still unexercised.
* `load_modules` (initramfs-tools' own) is a **no-op** here; the vendor modules are loaded inside
  `mountroot` by `scripts/halium`. Anything that needs a module-provided device (e.g.
  `/dev/watchdog`) must therefore arm itself *after* that, or poll for the device in the
  background.

### The blocker to resolve next
Reproducing the hang needs the Lumen rootfs on `userdata`; the log channel needs Android bootable
on `userdata`. Options, best first:
1. **Put the rootfs on its own logical partition in `super`** (`fastboot create-logical-partition`
   from fastbootd). Android ignores it, so adb and the log channel keep working, and our initrd is
   the `dynparts-lvm` variant which is built for dynamic partitions. Point `scripts/halium` at it.
2. **`rootfs.img` as a file on `userdata`** - what LuneOS's bluejay port does ("push `rootfs.img`
   and `android-rootfs.img` into an unencrypted `userdata`"). Needs userdata unencrypted, which
   breaks normal Android boot, so it costs the log channel.
3. Rootfs straight onto `userdata` (tonight's layout) and read pstore from our own initrd on the
   next boot, writing it somewhere readable. Most work, least certain.

### Useful external reference
`achunt2143/luneos-bootimg-bluejay` - the only other bluejay Halium 16 port. Confirms:
`SYSVIPC`, `FANOTIFY`, `NET_L3_MASTER_DEV` are KMI poison and must stay off (our
`kernel/lumen_defconfig` already excludes all three); they pin ACK `android14-6.1-2026-06_r7`;
their debug image gets an **adb shell inside the initramfs**, which is a far better channel than
our NCM/telnet rescue (3 of 14 boots tonight).

## 2026-10-15 — the container resets were a mali_kbase NULL deref (DECISIONS 022)
Root cause of every "the container resets the phone": `mali_kbase` stores the GPU client's **global**
tgid, then resolves it with `find_get_pid()` → `find_vpid()`, which is **namespace-relative**. In the
container's own pid namespace the lookup returns NULL and the Pixel glue dereferences it:
`gpu_dvfs_kctx_init+0x50`, `ldr x9, [x8, #2104]` (`task->real_cred`), fault address `0x838`.
Fix: `lxc.namespace.clone = mnt uts net` (no pid ns). Container then ran ~3.5 h, zero oopses.

Method notes worth keeping:
- **Disassembling the vendor .ko answers "which field is NULL"** without any source:
  `aarch64-linux-gnu-objdump -t mali_kbase.ko` for the symbol, then `-d --start-address=...`, and map
  the oops's `pc`/`lr` offsets onto it. `-r` names the called functions via relocations.
  The fault address in the oops (here `0x838` = 2104) confirms the exact struct field.
- **Checking which symbols a module imports is evidence too**: no `__task_pid_nr_ns` in `*UND*`
  ⇒ it cannot be using `task_tgid_vnr()` ⇒ it stores the global pid.
- kbase's ioctl type is **`0x80`**, not `'K'`. A wrong type returns `EPERM` (not `ENOTTY`) because
  kbase's pre-handshake path has a `default: return -EPERM`.
- **Give the `dmesg -w` stream a longer timeout than the experiment.** One inconclusive reset cost
  us the evidence: the stream's own 70 s `timeout` expired at 411.6 s, the exact second the phone
  wedged, so nothing was captured.
- `find / -xdev` will NOT find vendor modules — `vendor_dlkm` is a separate mount
  (`/mnt/vendor_dlkm/lib/modules`).
- Not the cause, don't chase again: `_find_key: OPP table not found (-19)` at mali probe (Pixel DVFS
  uses ECT, not OPP), and no mali/gpu module parameters exist in `/proc/bootconfig` or `/proc/cmdline`.

## 2026-10-15 — the HAL crash loop was our own vendor mount (DECISIONS 023)
`vndservicemanager` aborting on `selinux_status_open` took every vendor HAL with it, and the stock
`vndservicemanager.rc`'s `onrestart class_restart main/hal/early_hal` turned that into a whole-system
restart loop every ~5 s. Both because our `vendor_a` mount hid Droidian's `/usr/lib/droid-vendor-overlay`.

- **selinuxfs is mounted on the host, not in the container.** `lsm: capability,selinux` and
  `/sys/fs/selinux` exist on the Debian side; the container's mount namespace has neither, so Android
  userspace sees SELinux as disabled. Droidian's answer is `LD_PRELOAD=libselinux_stubs.so`, not
  exposing selinuxfs (which would invite Android init to load sepolicy against an unlabelled host).
- **overlayfs ignores bind mounts inside its lowerdirs.** Anything bind-shadowed under a path that
  later becomes an overlay lowerdir silently reverts to the underlying file. Order matters: real
  vendor → Droidian overlay → then the bind shadows.
- **Droidian's `libselinux_stubs.so` is a 0-byte placeholder**; the real one is in the GSI at
  `/android/system/lib64/`. An empty `LD_PRELOAD` fails silently.
- `getprop | grep -c "init.svc.*restarting"` is the fastest health check for the container.
- Container restarts after a `lxc-stop -k` do not work yet: Android init exits 11 right after
  "init second stage started!". Likely the HOST-side `/dev/__properties__` (431 entries) and
  `/dev/socket` that Droidian's `pre-start.sh` Halium-9 branch creates and binds in — they survive
  the container and a second init finds a populated property area. Clean boot works every time.

## 2026-10-15 — Phosh bring-up notes (DECISIONS 025)
- **Do not unmask `lxc@android`.** Six units `Require=` it and pull the container at boot; a fatally
  failing HAL then reboots the host into recovery, one `fastboot boot` per attempt. Ship the no-op
  stub instead. Clearing the dependency with an empty `Requires=` in a drop-in does not work —
  packaged *instance* drop-ins (`android-service@hwcomposer.service.d/20-phosh.conf`) sort later.
- **`getprop` on the host is a good health check** once bionic is bound at `/apex/com.android.runtime`:
  `getprop init.svc.vendor.hwcomposer-2-4` → `running`.
- Droidian's `android-service@hwcomposer.service` "fails" loudly (`waitforservice` cores) yet still
  finishes as a oneshot, which is enough for phosh's `BindsTo=`.
- After any hwcomposer client dies, restart the HAL: `lxc-attach -n android -- /system/bin/start
  vendor.hwcomposer-2-4` (Droidian's porting guide says the same).
- `grep -iE "ion"` matches `ACTION==` in udev rules — a grep that "matches everything" was my own bug.
- Writing a file as root via an ssh `sudo cmd > file` redirect leaves it `root:root 0600`, and the next
  run of the same command then fails with "Permission denied" on its own output file.

## 2026-10-15 — display bring-up: the bits that bite
- **wlroots' gamma LUT poisons the hardware.** phoc sets a `GAMMA_LUT`; this DPU applies it in its
  **regamma** block and gets it wrong, and regamma *stays enabled after phoc exits*. Any client that
  runs afterwards inherits mangled colour. Check with
  `head /sys/kernel/debug/dri/0/crtc-0/dqe/regamma/dump` (`regamma on` is the tell) and bypass with
  `echo Y > /sys/kernel/debug/dri/0/crtc-0/dqe/force_disabled`. This is why the colour bug seemed to
  come and go at random for a whole session.
- **A DQE result is only valid in the state it was measured in.** "force_disabled changes nothing"
  was true *while every block was already off*, and it wrongly eliminated the DQE for hours.
- **phosh after our shell: SIGHUP.** Qt's eglfs takes VT7; phosh.service then dies with
  `ExecStart=capsh ... (code=killed, signal=HUP)` because of `TTYPath=/dev/tty7` +
  `StandardInput=tty-fail`. Lighting the panel first does not help. A reboot clears it; phosh starts
  fine on a fresh boot.
- **phosh blanks the panel on idle** (`decon_disable`, `bl_power=4`) and the power key does not wake
  it — the key does not reach phoc. `gsettings set org.gnome.desktop.session idle-delay 0` stops it.
- **The phone discharges while plugged in** until
  `echo 1500000 > /sys/class/power_supply/main-charger/current_max` (−386 mA becomes +970 mA).
  Nothing negotiates USB-PD without Android's Type-C HAL. `usb/current_max` is read-only.

## 2026-10-15 (later) — shell + apps: the traps worth remembering
- **A client that never presents a frame is usually rendering through GL.** On LLVMpipe the
  compositor has no `EGL_WL_bind_wayland_display` and no dmabuf import, so the buffer is unreadable:
  the client connects, commits nothing we can show, and the shell has nothing to reveal. Check with
  `WAYLAND_DEBUG=1` on the client — no `wl_surface.attach` loop means buffers, not input. Fix is
  `GSK_RENDERER=cairo` / `LIBGL_ALWAYS_SOFTWARE=1`, not compositor code.
- **"The app doesn't react to touch" may mean the app isn't the foreground one.** Only
  `index === comp.current` is visible in the shell, so a client launched from a shell prompt gets no
  input at all. Launch through the shell (`LUMEN_SPIKE_LAUNCH=<desktop id>`) before concluding
  anything about input. That mistake cost a round of wrong diagnosis today.
- **Seat capabilities are not delivery.** `wl_seat.capabilities(7)` and a bound `wl_touch` prove
  nothing; grep the client's trace for `wl_touch.down` before believing touch works.
- **A popup with no compositor item kills the client** (`Error 71`), and the compositor segfaults
  after it. `autoCreatePopupItems` on the app's item is all that is needed — do not also create the
  item by hand.
- **Qt's compositor hides its extensions from `findChildren`.** A `QWaylandCompositorExtension` has
  no QObject parent; it records only its container, so look in `container->extensions()`. Same for
  anything created lazily per client (the text input appears on the first `get_text_input`).
- **Qt ships headers for classes it does not export.** `QWaylandInputMethodControl` and
  `QWaylandTextInputV3` both fail to link; reach them through the meta-object (string-based
  `connect`, `property()`), which needs no symbols.
- **`layer` is a FINAL property of `Item`** and `transient` is a reserved word in QML's parser.
  Both produce errors that do not name the cause ("Property value set multiple times" came from a
  second root `Component.onCompleted`, also worth knowing).
- **A QML compile error means the old binary is still running.** `cmake --build` fails but the
  previously built shell starts fine, so the phone looks like it ignored your change. Check for
  `Linking CXX executable` before testing behaviour.
- **The shell is a systemd service now:** `systemctl restart lumen-shell` after installing a build,
  and read it with `journalctl -u lumen-shell -f`. `/tmp/shell.log` only exists for manual runs via
  `run-shell.sh`.

## 2026-10-15 (evening) — using the phone as a phone: what broke
- **A stale window row stopped every app from launching.** `indexOfApp()` dereferenced
  `apps.get(i).surf.toplevel`, and one row whose client had gone threw
  `TypeError: Cannot read property 'toplevel' of null`. Because `launch()` calls it first, the
  exception aborted the launch *before* the splash: tapping a tile did nothing at all, with no clue
  on screen. Lesson: in QML, an exception in a function called from a signal handler is swallowed
  into a log line, so "nothing happens" is a plausible symptom of a thrown error. Check the journal
  for `TypeError` before assuming the launch path is wrong.
- **Firefox needs three prefs to be usable with a touchscreen**
  (`/usr/lib/firefox/defaults/pref/lumen-mobile.js`): `dom.w3c_touch_events.enabled=1` (without it a
  touch drag arrives as a mouse drag and *selects text* instead of scrolling -- the "finicky, at most
  it highlights" behaviour), `widget.wayland.text-input-v3.enabled=true` (without it Firefox never
  asks for a keyboard, so tapping a text box does nothing), and a mobile `general.useragent.override`
  plus `zoom.defaultPercent` (desktop pages laid out for 540 CSS px look tiny).
- **Settings took 13-25 s to appear and it was not rendering.** `cc-wwan-panel` blocks on a
  `org.freedesktop.ModemManager1` D-Bus activation that times out after 25 s. ModemManager is
  installed and enabled but `failed`, because it `Requires=ofono.service`, which sits in `activating`
  for ever (Droidian's RIL path). Masked ModemManager for now -- `systemctl unmask ModemManager`
  when the modem is actually worked on.
- **Wi-Fi needs the Android container.** With it stopped, `wlan0` exists but scans nothing. Start it
  with `sudo /usr/local/sbin/lumen-android-prepare && sudo lxc-start -n android -d` (527 services,
  9 networks scanned). It is deliberately not started at boot (DECISIONS 025).
- **Every reboot burns a boot-slot retry.** `fastboot flash boot` clears the slot's successful flag
  and Lumen never runs Android's `bootctl mark-boot-successful`, so `slot-retry-count:a` counts down
  (seen at 1) and then the bootloader drops to fastboot. `fastboot --set-active=a` resets it.

## 2026-10-15 (late) — two tools that ended the guessing
- **`shell/spike-qtwayland/tools-uinput-touch.c`**: a uinput virtual touchscreen/pointer/keyboard.
  `lumen-touch tap X Y`, `swipe X1 Y1 X2 Y2 ms`, `click X Y`, `key CODE`. Touch and swipe take
  **device** coordinates (0..1079, 0..2399); the pointer takes **logical** ones (0..539, 0..1199),
  because libinput maps an absolute device onto the screen while relative motion is in Qt's logical
  pixels. Getting that wrong sends the click to the screen edge and looks exactly like "the client
  ignores input".
- **Screenshots on demand**: build with `LUMEN_SPIKE_SHOT_WATCH=1`, then `touch
  /tmp/lumen-shot-request` and read `/tmp/lumen-shot.png`. This is what turned "Firefox is scaled
  small" from a description into a measurement. It grabs the lock screen and any app, so it stays a
  development aid behind an env var (docs/SECURITY.md).
- **Comparing screenshots by md5 is a cheap oracle** for "did that input do anything?" -- but the
  clock in the status bar changes every minute, so a difference is only meaningful if it is more than
  that. Look at the image before concluding.
- **A client launched from a shell prompt lands in recents, not the foreground**, so it receives no
  input at all. Three separate "no touch" results were this mistake. Launch through the tile path
  (`LUMEN_SPIKE_LAUNCH=<desktop id>`) before measuring input.

## 2026-10-15 (night) — audio: how far it got, and what is actually wrong
PulseAudio was crash-looping every few seconds, and systemd-coredump was burning two cores dumping
it — that churn, not the GPU, was a real part of "the phone feels sluggish". Masked for now:
`systemctl --global mask pulseaudio.service pulseaudio.socket` (undo with `unmask`).

Three findings, in the order they were peeled off:

1. **`library "libc.so" not found`** — the droid module loads the Android audio HAL through
   libhybris, which needs bionic at `/apex/com.android.runtime`. `lumen-android-prepare` creates that
   bind (apexd never activates the runtime apex on this port), but it was missing on this boot, so
   *every* hybris client was broken, not just audio. Re-running prepare restored it and the HAL
   started loading. **Check this first whenever a hybris client dies at startup:**
   `mountpoint -q /apex/com.android.runtime`.
2. **The HAL library name**: libhardware builds it from `ro.hardware`, which is `bluejay`, but the
   vendor only ships `audio.primary.gs101.so` and Android's stub `audio.primary.default.so`. An
   LD_PRELOAD answering `ro.hardware` with `gs101` did **not** change the outcome, so the selection is
   not where it fails (hybris resolves the property inside bionic, not through the
   `libandroid-properties` symbol we can interpose).
3. **The real wall**: `droid-util.c: Failed to open audio hw device : Invalid argument (22)`. The HAL
   loads and then refuses `adev_open`. On gs101 the audio HAL talks to the AoC (always-on compute)
   audio service in the container; `audiosystem-passthrough` is running, but nothing is serving the
   AIDL audio HAL. That is the next thing to chase: get `android.hardware.audio.service` (or the
   AoC services) up inside the container and check `lshal` before touching PulseAudio again.

Bluetooth is blocked on something simpler: `bluebinder` needs `/dev/vhci` and our kernel has no
`hci_vhci` module (`CONFIG_BT_HCIVHCI` is off). The Android BT HAL *is* running in the container and
`bluetoothd` is up, so a kernel rebuild with that option should be most of it — batch it with any
other kernel change.

## 2026-10-15 (night) — camera: how far it got, and the wall it hit
`droidian-camera` and `gstreamer1.0-droid` are installed, the camera HAL provider
(`android.hardware.camera.provider@2.7-service-google`) and `camera_service` both run in the
container, so the pieces exist. Three layers came off before the real blocker:

1. `gst-inspect-1.0 droidcamsrc` said *"No such element"* — the plugin was failing to load, not
   missing. (`gstreamer1.0-tools` was not installed either; install it before concluding anything.)
2. Loading it directly gave `library "libandroidicu.so" not found`: ICU moved into the
   **com.android.i18n apex** in Android 14, and we only extracted `com.android.runtime`.
   `lumen-android-prepare` now extracts and binds i18n too, which got the plugin to load
   (`gst-inspect-1.0 droidcamsrc` prints its factory details).
3. **The wall is Android's linker namespaces, which libhybris does not implement.** Two
   requirements contradict each other in a single flat search path:

   - vendor libs (`libgui`, `libui`, `libGLES_mali`) need **vendor's** `libc++.so`: only that copy
     exports `_ZNSt3__113__hash_memoryEPKvm`;
   - the GSI's `libstagefright.so` needs **system's** `libbinder.so`: only that copy exports
     `android::checkCallingPermission`, and vendor's shadows it when vendor comes first.

   Vendor-first fixes the first and breaks the second; system-first does the reverse. A merge
   directory holding just the one overriding library does not help, because the linker resolves by
   soname and whichever copy loads first wins for the whole process. Note the i18n apex ships its
   own `libc++.so`, so it must come **after** `/vendor/lib64` in `HYBRIS_LD_LIBRARY_PATH` or it
   shadows the vendor copy and breaks every vendor library.

   The honest routes from here are a device-specific library set (what a Droidian port ships), or
   namespace-aware loading in libhybris. Not an ordering tweak.

## 2026-10-15 (night) — the phone stands on its own, with one manual step
After the boot flash, two things decided whether the phone was usable without a laptop:

- **The boot slot.** `fastboot flash boot` clears the slot's successful flag, and Lumen never ran
  Android's `bootctl mark-boot-successful`, so the bootloader counted down the retries and dropped to
  fastboot (seen at `slot-retry-count:a = 1`). On gs101 the slot state is **not** a
  `bootloader_control` struct in `misc` -- offset 2048 holds something else entirely and the "BACB"
  magic appears nowhere in misc, metadata, devinfo or vbmeta -- so do not go looking for bytes to
  patch. Use Android's own tool through the container:
  `lxc-attach -n android -- /system/bin/bootctl mark-boot-successful`, and
  `... is-slot-marked-successful 0` to check (exit 0 = good). Slot a currently reports good, and the
  phone now reboots straight back into the shell in ~36 s.
- **The Android container still cannot start at boot**, even late. A unit ordered
  `After=lumen-shell.service` with an 8 s delay made the phone reboot itself about 45 s into two
  consecutive boots; only the third boot survived. That is DECISIONS 025 again, and a late start does
  not dodge it. The unit is kept in `scripts/lumen-android.service` but left **disabled**; Wi-Fi,
  Bluetooth and camera HALs need `sudo lumen-session container` after each boot.

So: the phone boots to the shell by itself, with the charger limit applied by `lumen-charge.service`,
and one command brings up the radios.

## 2026-10-15 (night) — starting the radios from the phone itself
The container cannot start at boot, so the shell now has a **"Start radios"** quick action in the
notification panel: it posts a notification and hands `lumen-android.service` to systemd
(`systemctl start --no-block`), rather than running `lxc-start` as a child of the compositor, so the
container gets its own cgroup and survives a shell restart. The unit needs `Delegate=yes` and
`KillMode=none`, or it reports success while the container never comes up.

Caveats learned while testing it:
- **The container starts once per boot.** A restart fails (Android init exits 11, milestone.txt), so
  after stopping it the phone must be rebooted before the radios can come back. The button is
  therefore a once-per-boot action, not a toggle.
- **Wi-Fi survives the container stopping** -- `wlan0` stays associated, so the container is only
  needed to bring the radios *up*.
- "Is the container running" is not the cgroup (it outlives a stop, and seven core services stay in
  it because `lxc-stop -k` cannot reap them without a pid namespace) -- it is whether the container's
  own `/system/bin/init` is alive.
- GNOME Console is installed, so the same thing can be done on the phone with a terminal: apps are
  launched as root by the shell, so `lumen-session container` needs no sudo.

## 2026-10-16 — storage: the rootfs image was never grown
Flatpak installs failed with "lack of storage" and GNOME Usage claimed 293.8 GB available on a 128 GB
phone. Both come from the same thing: **`/` is an 8 GB image file**, `/userdata/rootfs.img`, loop
mounted, on a **109 GB** userdata partition. It was 90% full (798 MB free); Usage's figure is it
summing the dozen loop devices the Android container brings.

Fixed live, no reboot: `truncate -s 48G /userdata/rootfs.img`, `losetup -c /dev/loop0`,
`resize2fs /dev/loop0` -> 48 G with 39 G free. The image is sparse, so the extra size costs nothing
until it is used, and ext4 grows online. `scripts/lumen-grow-rootfs.sh` does it with a check that the
target actually fits in userdata's free space. `e2fsprogs` is not in the image by default.

The rootfs build should size this properly (rootfs/README.md), and a first-boot grow would be better
still -- the phone should use its own flash without being told.

## The shell was locked to half the panel's refresh rate (2026-10-16)

Symptom: animations visibly sluggish. First instinct -- the scene is too expensive to draw -- was
wrong twice over.

1. A `FrameAnimation` counter only increments when the scene actually renders. Idle seconds read as
   "15 fps". Any fps measurement needs something animating continuously; `LUMEN_FPS_TEST=1` keeps a
   small item rotating for exactly that.
2. With that in place the rate was a *locked* 30 (and 15 with a panel open) on a 60 Hz panel. Values
   that are exactly half and a quarter of the refresh rate mean missed vblanks, not a slow scene.
3. `LUMEN_FPS_HIDE=wall,home,status,strip` (debug only, since removed) dropped every layer: an empty
   scene still ran at exactly 30 fps and still burned ~570% CPU, and `QSG_RENDER_TIMING=1` reported
   `time in renderer: total=0ms`. So: not our QML.

Fix: `QSG_RENDER_LOOP=basic`. eglfs defaults to the threaded loop, which on llvmpipe + `eglfs_kms`
here costs a whole vblank per frame. 60-63 fps everywhere afterwards, and idle CPU drops to 0%
because the basic loop does not spin. See DECISIONS 037.

Also: the screenshot watcher's trigger file is `/tmp/lumen-shot-request`, not `/tmp/lumen-shot`, and
a shot has to be copied only once its size has stopped changing -- copying as soon as the file is
non-empty yields a truncated PNG.

## Notification panel gotchas (2026-10-16)

- **`signal dndChanged(bool)` will not load.** A `property bool dnd` already generates `dndChanged`,
  so declaring the signal is "Duplicate signal name: invalid override of property change signal",
  and the whole component becomes unavailable (`Type NotificationPanel unavailable`). The request
  signal is `dndToggled`; the same trap waits for any `signal xChanged` next to `property x`.
- **A `ListModel` mangles nested arrays of objects.** Appending `{ actions: [{key, label}, ...] }`
  and reading it back in a Repeater gives `Cannot read property 'label' of undefined`. The action
  buttons travel as `JSON.stringify`'d text and are parsed in the delegate.
- **Newest at the bottom is the plain direction.** The launcher reverses its list with
  `verticalLayoutDirection: BottomToTop` because it selects upward, but the notification list is
  appended to, so reversing it put the newest on top -- the opposite of the handoff. Plain
  direction plus `positionViewAtEnd()`.
- The shell can only claim `org.freedesktop.Notifications` once the launcher's private session bus
  is up, so registration hangs off `Launcher::sessionBusReady`. To send a test notification from a
  shell prompt, that bus is the newest `/tmp/dbus-*`:
  `DBUS_SESSION_BUS_ADDRESS="unix:path=$(ls -t /tmp/dbus-* | head -1)" gdbus call ...`.
- A test script that starts the shell but does not build it will happily run a stale binary: the QML
  is compiled into the executable, so an edited `.qml` on the device changes nothing until
  `cmake --build`.

## The control panel took seconds to open (2026-10-16)

`Controls::refresh()` read Wi-Fi, rfkill and power-profile state with `QProcess::waitForFinished()`
on the GUI thread -- four waits of up to 1.5s, all of them run from `setActive(true)` the moment the
panel opened. Every probe is asynchronous now, the properties update as answers arrive, and a slow
30s poll keeps the state warm while the panel is closed so it opens showing the truth.

## Apps that "cannot be closed", and why the first two fixes failed (2026-10-16)

Chasing this took far more rounds than it should have, so the dead ends are worth recording:

- `surface.client` does not exist on an **XdgSurface**; `client` (and `destinationSize`) live on the
  `wl_surface` underneath, so `entry.surf.surface.client`. Reading the wrong one gives `undefined`,
  a pid of 0, and a watchdog that silently queues nothing.
- Comparing a stored surface object against `model.get(i).surf` does **not** work: a `ListModel`
  hands out a new wrapper each time. The same applies to a plain string stashed in a `property var`
  -- the app id queued at close time did not compare equal to the live one. Give each row a `uid`
  the shell controls and match on that.
- `pkill -f gnome-calls` over SSH kills the SSH command too, because the pattern matches its own
  command line. `pkill -f "[g]nome-calls"`.
- The uinput injector drops taps now and then; a test that taps once and judges the result can be
  wrong either way. Tap in a loop until a log line proves the press landed, then measure.
- A test script that starts the shell without building it runs the previous binary. Make the runner
  build first and refuse to start if the binary is older than the sources.

## Sizing clients in their own units breaks input (2026-10-16)

Configuring apps with `width * devicePixelRatio / outputScale` (540x1114 instead of 400x825) makes
Firefox fill the screen -- and breaks touch in every app. The client lays out in its 540 units while
the `ShellSurfaceItem` stays 400 wide (anchors.fill), and Qt delivers input in *item* coordinates
without rescaling, so taps land somewhere else in the window and never activate anything. Measured
with GNOME Calculator: at 540 it took no digits at all; back at 400 the same taps typed.

Reverted to the shell's own units for now (`clientScale: 1`). The proper fix is probably to drop
`anchors.fill`, let the item take the surface's size (`sizeFollowsSurface`) and scale it into the
layout with `transformOrigin: Item.TopLeft` -- Qt maps events through an item's transform, so input
would stay correct while the buffer still covers the screen 1:1. Untested; the owner stopped this
line of work to keep the phone usable.

## The blue droplets in text fields (2026-10-17)

The owner saw blue blobs pile up in GNOME Text Editor -- "the more characters you type, the more
blue droplets pop up" -- clustered at the start of the line rather than following the caret.

They are **GTK's touch text handles**. Ruled out first, with logging on the device: they are not
`xdg_popup`s (zero popups are ever created while typing) and not subsurfaces. Driving the app with
pointer events instead of touch (`pointerQuirk` in `AppLayer.qml`) makes them disappear completely
and the typed text reads normally -- proof of what they are.

That is not the fix, though: with pointer input GTK stops requesting an input method, so
`InputMethodBridge` never reports `wantsInput` and the on-screen keyboard no longer appears when a
field is focused. A keyboard that appears is worth more than a tidy caret, so GTK apps keep touch
and the droplets stay for now.

What is left to find out is why the handles stack instead of following the caret -- phosh runs the
same GTK apps over touch without this. The next thing to look at is damage: whether the handles are
drawn into the app's own shm buffer and our compositor leaves stale pixels when the client repaints
only part of it.

## Trusty: what the secure side says, and three theories killed (2026-10-17)

The TEE keeps its own log at `/dev/trusty-log0`, and it is the most useful thing on the device:

    boot args 0x*** 0x*** 0x1000 0x0
    initializing trusty (Project: slider, Build: 14479685, Built: 20:54:31 Nov 21 2025)
    otp-proxy-srv: 155: service is online
    validate_descr:1158: unexpected status 1

Only **one** Trusty service comes online, and then the descriptor complaint. Downstream:
`/dev/trusty-ipc-dev0` never appears, `GO_ONLINE` is never logged, the trusty IRQ (GICv3 13) reads
**zero on every core**, GSA cannot open a TZ channel, the AoC never starts, there is no sound card.

Killed since:

1. **"It only starts once per TEE lifetime, so reboots fail."** A full cold boot (power off, press
   power) fails identically. It is not a warm-reboot artifact.
2. **"`trusty-ipc` binds the virtio device before `VIRTIO_START`, so the TEE sees status 1
   (`VIRTIO_CONFIG_S_ACKNOWLEDGE`)."** Attractive -- `trusty_parse_device_descr()` really does
   register the vdevs before `trusty_virtio_start()` -- but the boot log orders it the other way:
   `trusty-virtio ... initializing done` (after START) comes *before* `trusty_ipc virtio0: vring0`
   (at bind). So tipc binds after START, exactly as on stock. Also worth knowing: modules are
   loaded by the **initramfs**, not the rootfs loader, so editing `/usr/local/sbin/lumen-load-vdlkm`
   on the phone changes nothing at boot.
3. **"Re-probe the device with virtio auto-bind off."** `echo 0 > /sys/bus/virtio/drivers_autoprobe`
   then unbind/bind `trusty-virtio` **panics the kernel and reboots the phone**. Do not do this
   again on a device you care about.

Also contradictory and still unexplained: our side logs `initializing done` with no "failed to start
virtio", so `SMC_SC_VIRTIO_START` returned success, while the TEE logged a rejection in the same
breath. The next step is the instrumented `trusty-virtio.ko`/`trusty-ipc.ko` (prints on the return
of GET_DESCR and START, and on any control message arriving), built with
`tools/bazel build --config=bluejay --config=use_source_tree_aosp //private/google-modules/trusty:trusty`
-- the plain `--config=bluejay` build fails because it tries to download GKI prebuilts from Google's
internal server (501).

## Trusty: it was our module order all along (2026-10-17, later)

Full reasoning in DECISIONS 046. The chase, including the things that cost time:

**Killed: the device tree.** The open question from the last session was whether our DT's trusty
nodes differ from stock. They do not. The trusty node was extracted from the live kernel and from
the stock `vendor_boot.img` (scan for `d00dfeed`, then `dtc -I dtb`): both are exactly

    trusty { compatible = "android,trusty-smc-v1";
             irq { compatible = "android,trusty-irq-v1"; ipi-range = <0x08 0x0f 0x08>; };
             log { ... }; virtio { ... }; }

There are no `interrupt-templates`/`interrupt-ranges` on either side, so their absence is normal.

**A procfs trap.** `find /proc/device-tree -iname "*trusty*"` returns **nothing** even as root,
while `grep -rl trusty /proc/device-tree/` finds `/proc/device-tree/trusty/compatible`. Do not
conclude a DT node is missing from a `find` on procfs — it misses directories there. This nearly
sent the session down a "the DT has no trusty node" path.

**Killed: a missing /dev node.** `/proc/devices` has major 498 `trusty_ipc` and the class
`/sys/class/trusty_ipc` exists, so it looked like the device might exist in sysfs with only the
`/dev` node missing (a udev problem). It does not: the class directory is empty, and
`trusty-ipc.c` creates the cdev from `create_cdev_node()`, which is called from `_go_online()`. No
GO_ONLINE means no device node, by design.

**`rmmod trusty_virtio` reboots the phone.** The plan was to test the ordering theory live, without
a reboot: `trusty_virtio` has zero users, so unload it and reload it with `trusty_ipc` already
registered. The `rmmod` took the phone down instead (it came back into Lumen by itself, nothing
lost, and `/sys/fs/pstore` kept no record, so panic vs SoC reset is unknown). DECISIONS 044 already
warned that unbind/re-probe panics; `rmmod` is the same wall. Test ordering changes with
`fastboot boot`, not live.

**`force_reload` on the AoC also reboots the phone.** With Trusty working, the AoC was attached but
`revision = Offline`, so `echo 1 > /sys/devices/platform/19000000.aoc/force_reload` looked like the
way to boot its firmware. The write blocks and the phone resets. Don't.

**Getting to fastboot needs no buttons.** The handoff says the buttons are the only way in because
Lumen has no adb. Not so:

    sudo systemctl reboot --reboot-argument=bootloader

lands the 6a in fastboot from a running Lumen — systemd passes the string to `reboot(2)`
`RESTART2` and the gs101 reboot handler honours it. Verified twice this session.

**How to rebuild just the initrd for a test boot.** The flashed `boot-lumen-real.img` is header v4
with `kernel=17492930`, `ramdisk=6271277`, cmdline `loglevel=7 printk.devkmsg=on`. Note the v3/v4
header puts `ramdisk_size` at offset **12** (offset 16 is `os_version`) — reading the wrong offset
makes it look like the image has no ramdisk at all. To change only the initrd, reuse the running
kernel verbatim:

    # kernel = bytes [4096, 4096+kernel_size) of the flashed image
    scripts/make-initrd.sh ~/lumen-work/initrd/initrd.img-touch-arm64 initrd-new.img
    python3 ~/lumen-work/kernel-bluejay/tools/mkbootimg/mkbootimg.py --header_version 4 \
        --kernel kernel.lz4 --ramdisk initrd-new.img \
        --cmdline "loglevel=7 printk.devkmsg=on" --output boot-unstamped.img
    scripts/kernel-bootimg.sh boot-unstamped.img ~/lumen-work/factory/stock-img/boot.img boot-new.img
