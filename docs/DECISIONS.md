# Decision log

Append new entries at the bottom. Format: number, date, decision, why, alternatives considered. Don't rewrite past entries — supersede them with a new one.

---

### 001 — Halium over mainline kernel (2026-10-09)
**Decision:** Use the Pixel 6a's downstream vendor kernel with Halium + libhybris.
**Why:** Gets working GPU, modem, audio, sensors via vendor blobs in weeks rather than years; vendor kernel has tuned power management; runtime overhead (~100–200 MB RAM, estimate) is negligible on a 6 GB device; maintainer already has kernel experience on this device.
**Alternatives:** Mainline kernel (cleaner, open drivers, modern kernel — but Tensor mainline support is limited and modem/camera effectively unreachable for a solo dev). Mainline pieces may be explored later as side projects.

### 002 — Debian base via Droidian tooling (2026-10-09)
**Decision:** Debian userland, reusing Droidian's build tooling and device-port template.
**Why:** Largest package base; Droidian has already solved most Halium-on-Debian problems.
**Alternatives:** Alpine (lighter, musl/OpenRC, but less Halium tooling to reuse).

### 003 — Phoc + forked Phosh for the UI (2026-10-09) — SUPERSEDED by 008
**Decision:** Phoc compositor; fork and restyle Phosh.
**Why:** Polished mobile shell from day one; GNOME mobile apps integrate cleanly. Lighter than full GNOME.
**Alternatives:** Full GNOME (too heavy), fully custom shell on wlroots (more control, much more work — possible later), Plasma Mobile (heavier), Sxmo (minimal but not the target look).

### 004 — No Waydroid in the default image (2026-10-09)
**Decision:** Drop Waydroid by default; rely on native Linux apps, web apps, and Matrix bridges.
**Why:** Waydroid is the largest attack surface and costs ~1–1.5 GB RAM (estimate) plus battery; it still can't run Play Integrity apps (Wallet, most banking).
**Open:** Whether to offer an optional, off-by-default, sandboxed compatibility mode, or adopt Android Translation Layer (ATL) once mature. Revisit after Stage 4.

### 005 — Tap to pay is out of scope (2026-10-09)
**Decision:** No NFC payments, by any route.
**Why:** Requires Visa/Mastercard token-requestor certification and issuer agreements; Waydroid route also fails (Play Integrity, no NFC passthrough). Recommended workaround for users: a payment-capable watch or ring.

### 006 — Unified messaging via self-hosted Matrix bridges (2026-10-09)
**Decision:** One Matrix client as the default messaging app, with self-hosted mautrix bridges for WhatsApp, Instagram/Messenger, Discord, Telegram, Signal. Teams stays a separate web app.
**Why:** Biggest single fix for the app gap; self-hosting avoids trusting a third party with decrypted messages.
**Alternatives:** Beeper (easier, but trusts their infrastructure), Ferdium-style tabbed wrappers (desktop only, heavy).

### 007 — Reuse over reinvention (2026-10-09)
**Decision:** Prefer existing open-source components at every layer; no custom app framework or SDK.
**Why:** Solo maintainer; the project's value is integration, hardening and polish.

### 008 — Full custom Metro-style ("tile UI") shell (2026-10-10)
**Decision:** Replace the Phosh-fork plan with a full custom shell in Qt/QML inspired by the Windows Phone / Lumia design language. The shell is also the Wayland compositor. Stock Phoc + Phosh is kept only as a temporary bring-up shell for Stage 2 hardware validation.
**Why:** Gives the OS a distinctive identity; flat tile design suits a lightweight OS; QML is well suited to the motion (tilt, turnstile, tile flips) that defines the style; the shell must be the compositor to animate app windows.
**Base:** Qt Wayland Compositor preferred; Mir + QML (Lomiri's approach) is the alternative. **To be confirmed by the Stage 0 nested prototype spike** — update this entry with the result.
**Spike result (2026-10-10): Qt Wayland Compositor confirmed.** The nested spike (`shell/spike-qtwayland/`) ran real GTK4 apps GPU-rendered via linux-dmabuf. It got start tiles, app list, gestures, recents, splash and turnstile working in a few hundred lines, and was tried on a touchscreen laptop. Mir was not prototyped: Qt met every spike goal, so it stays the fallback if the libhybris GPU path fails in Stage 5a. Open risk carried forward: the Qt 6 hwcomposer QPA plugin (precedents are Qt 5).
**Costs accepted:** Stage 5 becomes the largest piece of work in the project; the shell must reimplement lock screen, notifications, action center and keyboard integration that Phosh provided; GTK/libadwaita apps won't look fully native; the shell is new privileged code (see SECURITY.md).
**Constraints:** use the design language only — no Microsoft assets or Segoe UI (use Selawik); don't use the name "Metro"; live tiles fed by the OS, never dependent on app developers.
**Alternatives:** Hybrid (keep Phosh, replace only the home screen — faster but limited motion and inconsistent feel); retheme Phosh (quickest, doesn't feel like the target design).

### 009 — OS name: Lumen (2026-10-10)
**Decision:** The OS is called **Lumen**. Lowercase `lumen` is used in package, binary and service names (e.g. `lumen-shell`).
**Why:** Short and easy to say. It nods to Lumia without using any Microsoft mark, and "light" suits a lightweight OS.
**Alternatives:** MetroOS (rejected: "Metro" is the name Microsoft dropped after a trademark dispute with Metro AG, and CLAUDE.md forbids it), TileOS, Pivot, Turnstile, Panorama.
**To verify:** check for existing projects or trademarks named Lumen in software/OS before public launch, and pick a distinctive repo/domain name (e.g. `lumen-os`).

### 010 — Stage 0 research findings (2026-10-10)
Desk research only. Nothing has been tested on the device yet.
- **Support window:** Google guarantees Pixel 6a security updates until **July 2027**. After that the vendor kernel stops getting upstream security patches (see SECURITY.md, accepted risks).
- **Halium version:** the Halium manifest has `halium-13.0`, `halium-14.0` and `halium-16.0` branches. The 6a's vendor image is Android 16, so **target `halium-16.0`**. Treble lets a newer system image run on an older vendor image, but not the other way round.
- **Droidian compatibility:** Droidian has confirmed Halium 12 support only. The project is still active (Droidian 101, with 102 in development). Halium 16 support in Droidian is **unconfirmed**: ask on the Droidian forum or Matrix before Stage 1. If unsupported, fall back to Droidian's rootfs tooling with our own Halium 16 adaptation.
- **Prior Tensor work:** no Halium, Droidian or Ubuntu Touch port for gs101/gs201 exists. A UBports Pixel 6 port was attempted and never finished. **Consequence:** Stage 1 has no device tree to copy. Budget extra time, and keep build logs because they are useful for others (and for videos).
- **Bootloader anti-rollback:** the Android 13 update raised the 6a's bootloader anti-rollback counter. Flashing an older bootloader can hard-brick the device. We pin to the current Android 16 vendor/bootloader rather than downgrading. Added as device-safety rule 6 in CLAUDE.md.
- **Custom AVB key:** Pixels support `avb_custom_key`, and other custom OSes relock with it (the boot warning changes from orange to yellow). Relocking wipes data. Verifying a Halium/Debian image signed with our key is untested and stays a Stage 6 experiment.
- **Compositor on libhybris:** Qt Wayland compositors run on libhybris in Sailfish OS (Lipstick) and AsteroidOS through `qt5-qpa-hwcomposer-plugin`. Mir runs on it in Lomiri. Both bases have precedent, so the choice comes down to the nested spike. Note that the precedents are Qt 5, while the spike uses Qt 6: check for a Qt 6 hwcomposer QPA plugin or port one.

### 011 — Default apps: GNOME mobile apps + Flathub; gap-list week skipped (2026-10-10)
**Decision:** Ship the GNOME mobile-friendly apps as defaults (Calls, Chats, Contacts, Clocks, Maps, Web, Camera, etc. — see ARCHITECTURE.md → Apps) with GNOME Software + Flathub as the app store. Skip the Stage 0 "one week on web apps" gap-list exercise.
**Why:** The maintainer is happy with the GNOME app set and the Flathub store, and doesn't need to validate a daily-app gap before building. This meets the Stage 0 gap-list exit criterion by decision instead of by trial.
**Revisit:** In Stage 4, if a daily app turns out to have no workable replacement.

### 012 — Gesture navigation, recents and app list in the tile UI (2026-10-10)
**Decision:** The shell uses Android-style gestures instead of navigation buttons: swipe up from the bottom goes home, swipe up and hold opens recents, and an edge swipe goes back. The app list and tiles are built from freedesktop `.desktop` files and icons. App windows are always maximized, with GTK window buttons removed via the `button-layout` GSettings default.
**Why:** The maintainer asked for gestures and a recents view. Using `.desktop` files means every installed app (native or Flatpak) appears with no per-app work. Hiding window buttons makes desktop-capable GTK apps look like phone apps.
**Known gap:** Linux apps have no system "back" API. Back is sent as Alt+Left, which libadwaita navigation views, Kirigami page stacks and browsers handle, and other apps ignore.
**Alternatives:** WP-style hardware-like back/start/search button bar (the first spike had this; dropped in favour of gestures).

### 013 — The 6a runs Android 17: Halium/vendor version gap (2026-10-10)
**Finding:** The spare 6a reports Android 17 (build `CP41.260828.005.A6`, bootloader `bluejay-17.0-16191892`, security patch 2026-07-05), not Android 16 as assumed in 010. Halium's newest branch is still `halium-16.0`. The phone is stock, locked, and `get_unlock_ability: 1` (unlockable).
**Why it matters:** Treble guarantees that a *newer* system image runs on an *older* vendor image, not the reverse. A Halium 16 system on an Android 17 vendor image is unsupported, though it may work, since HALs are versioned AIDL interfaces.
**Decision:** Keep the Android 17 vendor image and **do not downgrade**. Going back to Android 16 means flashing an older bootloader, and whether the 16→17 update raised the anti-rollback counter is unknown (device-safety rule 6). Plan:
1. Kernel work first: build the stock Android 17 bluejay kernel, then add the Halium config fragments. This doesn't depend on the Halium system version.
2. Try `halium-16.0` against the Android 17 vendor image and log what breaks.
3. Ask the Halium/Droidian community about a `halium-17.0` branch. If none is coming, forward-porting the Halium patches to Android 17 becomes a Stage 1 task.
**Supersedes:** the "target `halium-16.0`" line in 010.

### 014 — Spare 6a downgraded to Android 16; target `halium-16.0` (2026-10-10)
**What happened:** The maintainer downgraded the spare 6a from Android 17 to a stock Android 16 factory image themselves, against the caution in 013. It worked: the phone now reports Android 16, build `CP1A.260405.005`, bootloader `bluejay-16.4-14548185`, baseband `g5123b-145971-260109-B-14688209`, security patch 2026-04-05, locked and `verified boot: green`. So the 16→17 bootloader update did not raise the anti-rollback counter above 16.4.
**Decision:** Stage 1 targets **`halium-16.0`** on the Android 16 vendor image, matching versions as Halium recommends. Pin this exact build (`CP1A.260405.005`) for kernel source, factory images and vendor blobs.
**Supersedes:** 013's "keep Android 17, don't downgrade" plan.
**Still applies:** never flash a bootloader older than `bluejay-16.4-14548185` (the Android 13 anti-rollback bump is still in force). Don't take Android 17 OTAs on this phone unless we deliberately move Lumen to a newer Halium.

### 015 — Build storage split: laptop NVMe for active builds, external HDD for bulk (2026-10-10)
**Decision:** The build container mounts two places. `/work` is `~/lumen-work` on the laptop NVMe: the tree currently being built, its build output and ccache. `/bulk` is `/mnt/lumen`, a 250 GB external HDD: factory images, `repo` mirrors and downloads, archived builds, and copies of partition backups.
**Why:** The external disk is a 2.5" HDD in a USB 2 enclosure (about 30 MB/s, and it dropped out several times before settling), which is far too slow for compile I/O. The NVMe is fast but has only about 29 GB free, because Linux has a 92 GB partition next to Windows. Kernel work (about 20 GB) fits on the NVMe. For Halium, keep `.repo` (git history) on `/bulk` and only the checkout and `out/` on `/work`, and prune between builds.
**Also:** the container runs with `--security-opt label=disable` rather than `:z` relabelling, because relabelling walks every file of huge source trees on each start.
**Revisit:** a USB 3 SSD or a bigger Linux partition would remove the split.

### 016 — Kernel strategy: stock-compatible GKI + the phone's own modules (2026-10-10)
**Finding:** prior Halium work on bluejay exists after all (correcting 010): LuneOS's `luneos-bootimg-bluejay` (Herrie82; fork at github.com/achunt2143/luneos-bootimg-bluejay), targeting the Halium 16 GSI. It reached a KMI-verified kernel but no UI yet. Its approach matches what we found on-device the same day.
**What we learned on-device (kernel/README.md):** Google's GKI config lacks options systemd/Halium need (`DEVTMPFS`, `FHANDLE`, namespaces, `AUTOFS`, AppArmor…), so **a custom kernel is unavoidable**. A self-built GKI rejects Google-signed GKI modules (`CONFIG_MODULE_SIG_PROTECT`). Rebuilding and flashing our own `vendor_dlkm` hung the phone before USB came up.
**Decision:** Build **only the kernel** (GKI from source at the ACK tag matching the phone), adding Lumen config through a Kleaf `--defconfig_fragment` (`kernel/*_defconfig`, `scripts/kernel-build.sh`). Keep the phone's **stock `vendor_boot`/`vendor_dlkm` modules untouched**. To make that work, turn off `MODULE_SIG_PROTECT` (a loader policy, not part of the KMI). Every config change must keep the KMI intact: LuneOS reports that `SYSVIPC`, `FANOTIFY` and `NET_L3_MASTER_DEV` make 203/203 stock modules fail, so those stay off unless handled another way.
**Why:** kernel-only changes can be tested with `fastboot boot` (nothing flashed), and the hardware drivers stay Google's, the same blobs Halium needs anyway.
**Alternatives:** rebuild and flash all modules (`vendor_boot` + `vendor_dlkm`). That's more control and more breakage, and it's what hung the phone. Kept only as a fallback; `scripts/make-vendor-dlkm.sh` stays for that.

### 017 — Use the UBports CI Halium 16 GSI, don't build Halium (2026-10-10)
**Decision:** Use the prebuilt Halium 16 arm64 GSI (`android-rootfs.img`) from UBports' Jenkins (`generic_arm64/halium-16.0`), pinned to build #98 by sha256 and source list (`halium/README.md`).
**Why:** it's a generic image built from Halium's `halium-16.0` manifest, used by Ubuntu Touch GSI ports and LuneOS's bluejay port. Building it ourselves would need about 150 GB and many hours, which the laptop can't do. Android 16 (SDK 36) matches our Android 16 vendor image.
**Alternatives:** build `halium-16.0` from source on a bigger machine (only if we need patches the CI image lacks).
**Risk:** the CI may prune old builds, so we keep a local copy of the pinned artifact.

### 018 — Debian rootfs: start from Droidian's API 33 rootfs, upgrade HAL clients per service (2026-10-10)
**Finding:** Droidian (Debian trixie based) ships adaptations up to API 33 only (no 34–36), confirmed in its package archive. The API level selects just the Android HAL client packages (radio via `ofono-binder-plugin`, Bluetooth via `bluebinder`, audio via PulseAudio droid modules, quirks) plus a packaged GSI. `libhybris` itself is one generic package.
**Decision:** For Stage 1, use Droidian's stable prebuilt `phosh-phone-rootfs-api33-arm64` (release 101.20251130, pinned by sha256 in `rootfs/README.md`), replacing its GSI with our Halium 16 GSI (017). In Stage 2, check each HAL client against the 6a's Android 16 HALs and upgrade or patch as needed (radio/calls/SMS first, then audio, Bluetooth). Later, build our own rootfs with Droidian's debos recipes (`droidian-releng/rootfs-templates`) once we customise it.
**Why:** Stage 1's goal (boot + SSH over USB) doesn't depend on any HAL client. A prebuilt rootfs gets us there fastest, and Droidian already solved the Debian side of Halium.
**Alternatives:** plain Debian + Halium's libhybris from scratch (more work, no telephony integration); Ubuntu Touch rootfs (not Debian, different shell stack).

### 019 — The spare 6a took the Android 17 OTA and was relocked; restored to Android 16 (2026-10-14)
**What happened:** The spare 6a was found on Android 17 (`CP3A.261005.002.A1`, bootloader `bluejay-17.0-15681480`, security patch 2026-10-05), bootloader **locked**, `verified boot: green` — i.e. it had taken the Android 17 OTA that CLAUDE.md told us to refuse, and had been relocked. All Lumen images (rescue boot, Debian userdata, patched vbmeta, ext4 metadata) were gone. Same device: serial `REDACTED-SERIAL`, so the 2026-10-10 partition backups still apply (device-safety rule 4 satisfied).
**Anti-rollback check before downgrading:** `fastboot getvar anti-rollback` is unsupported on this bootloader; the Tensor counters are `ap-ar-s` (secure/enforced) and `ap-ar-ns`. On Android 17 they read **`ap-ar-s:3`, `ap-ar-ns:6`**, and `ap-ar-s` was also 3 when read on this device before (`sbdp:ar-check:no`, `sbdp:ar-update:no`). Together with 014 — where this same 17→16 downgrade was performed successfully — the 16↔17 bootloader change does **not** raise the secure ARB above 16.4.
**Decision:** Restored to the pinned baseline: `fastboot flashing unlock` (unlock ability was 1), then the `CP1A.260405.005` factory image. Bootloader is back to `bluejay-16.4-14548185`, baseband `g5123b-145971-260109-B-14688209`. The alternative — re-pinning the whole stack (kernel ACK branch, `modules-stock-*.txt`, GSI choice in 017) to Android 17 vendor — was rejected: it invalidates 014/016/017 for no gain while Stage 1 is still unfinished.
**Why it matters:** rule 6's ceiling is unchanged (never flash below `bluejay-16.4-14548185`), but "don't accept Android 17 OTAs" needs enforcing on the device, not just in this repo: **turn off Automatic system updates in Developer options on every wipe**, since a factory flash re-enables it.

### 020 — Initrd must load vendor modules in passes, and the GSI must sit beside rootfs.img (2026-10-15)
**What was broken:** Stage 1 had been stuck since 2026-10-10 on a boot that hung silently — no panic, no watchdog reset, nothing on USB — and on a rescue shell that "only enumerated ~50% of the time". Both had one cause and one consequence:
1. `scripts/halium`'s `load_kernel_modules()` runs a single `modprobe -a` pass over `modules.load`, which is **not dependency-ordered** (stock Android init resolves order through `modules.dep`). Measured on device: single pass in list order loads **88 of 203** modules and leaves `/sys/class/udc` **empty**. UFS is a module on Tensor, so without the full set there is no storage — `userdata` can never appear and the initrd stalls — and with no UDC the rescue gadget's `echo "" > UDC` bind silently fails, which is the "flaky" rescue. Loading in **passes until a pass makes no progress** gives **203/203** and `udc=[11110000.dwc3]`. The kernel also only applies `module.param=` to built-ins, so matching `/proc/cmdline` options must be handed to each `insmod` (treating `-`/`_` as equivalent) or e.g. `fips140` fails in self-test.
2. `identify_file_layout()` sets `file_layout="halium"` whenever `/tmpmnt/rootfs.img` exists, and that branch mounts the Android image from `/tmpmnt/android-rootfs.img` — beside `rootfs.img` on userdata. Our image shipped the GSI only *inside* the rootfs at `/var/lib/lxc/android/android-rootfs.img` (where the `subdir` layout expects it), so Android never mounted: "WARNING: Failed to mount Android system.img", API level 0, "device is unknown", and the boot died after `switch_root`.

**Decision:** Both fixed in the build, not on the device:
- `scripts/make-initrd.sh` patches `load_kernel_modules()` to do multi-pass loading with cmdline params.
- `scripts/make-userdata.sh` now places the GSI next to `rootfs.img` (defaulting to the copy inside the rootfs) and verifies it is present before declaring the image built.

**Why this way:** it matches the only other bluejay Halium 16 port (`achunt2143/luneos-bootimg-bluejay`), whose `init-gki-modules` patch exists for the same two reasons and documents the same panic we reproduced (`exynos4_timer_resources: unable to determine tick clock rate`, from `clk_exynos_gs` loading before `cmupmucal`).

**Result:** Stage 1's exit criterion met — Droidian 101 boots on our 6.1.145 kernel and `ssh droidian@10.15.19.82` works over USB. `lxc@android` still fails; that is Stage 2.

**Also recorded:** a panic cannot reboot this phone ("Reboot failed -- System halted"); the SoC watchdog does it ~90 s later, which is why ramoops survives and `bootreason` is `watchdog,apc,early`. A forced power+vol-down reset wipes DRAM and the log with it. The initrd can put the phone in fastboot itself by writing `bootonce-bootloader` into `misc` (the BCB) — no cold boots needed between tests.

### 021 — Android container: namespaces, /dev nodes, vendor partition and vendor_dlkm modules (2026-10-15)
**Measured on device**, all from real error messages (see `milestone.txt` milestone 8):
1. **Namespaces.** `lxc-start` fails with "Invalid argument - Failed to clone a new set of namespaces". `unshare` per namespace shows this kernel can clone mnt/uts/net/pid/cgroup/time but **not ipc or user** — `/proc/self/ns` has no `ipc` or `user` entry, because `CONFIG_IPC_NS` needs `SYSVIPC` and both it and `USER_NS` are KMI poison on Tensor (LuneOS measured 203/203 vendor modules failing with them on). LXC clones ipc by default. **Fix:** `lxc.namespace.clone = mnt pid uts net`. Android uses binder, not SysV IPC. `lxc.namespace.keep = ipc` does *not* work.
2. **No `/dev` nodes.** With `lxc.autodev = 0` over a bare tmpfs `/dev`, LXC cannot set up init's stdio: "Can't open /dev/null", then init dies on SIGHUP. **Fix:** bind `/dev/null`, `zero`, `full`, `random`, `urandom` in.
3. **The phone's vendor partition was never mounted.** Android init reaches second stage and aborts: "Failed to read /vendor/etc/selinux/plat_sepolicy_vers.txt" → `SelinuxGetVendorAndroidVersion` → `InitFatalReboot`. The initrd's `parse-android-dynparts` *does* map `/dev/mapper/vendor_a` etc., but nothing mounts it; the container's `/vendor` held only Droidian's thin overlay. **Fix:** mount `vendor_a` at the container rootfs `/vendor`.
4. **The second-stage modules were never loaded.** `vendor_boot` carries 203 modules (the initrd loads those, DECISIONS 020); **`vendor_dlkm` carries ~318 more**, including `mali_kbase.ko` and the Exynos display drivers, which Android's own init normally loads from `/vendor/lib/modules`. Without them there is no GPU: no `/dev/mali0`, empty `/dev/dri`, `gpu_probe` SIGSEGVs and the composer HAL crash-loops. Loading them in passes gets **203 → 312** modules and `mali 1c500000.mali: Probed as mali0`, with `/dev/mali0` and `/dev/dri/{card0,renderD128}` appearing.

**Decision:** 3 and 4 go in `rootfs/overlay/usr/local/sbin/lumen-android-prepare` + `lumen-android-prepare.service` (ordered `Before=lxc@android.service`); 1 and 2 are appended to the container config by `scripts/make-rootfs.sh`.

**And: `lxc@android` ships DISABLED.** Android init reboots the *host* when a HAL fails fatally ("InitFatalReboot" → "Reboot ending, jumping to kernel"). While graphics is broken that resets the phone, and the fallback boot (stock `boot` + our `userdata`) lands in Android recovery — an unusable image and several lost debugging cycles. Dropping `sys_boot` from the container did **not** reliably prevent it. So Lumen boots without the container and it is started by hand:

    sudo /usr/local/sbin/lumen-android-prepare && sudo lxc-start -n android

Re-enable it once the composer HAL stops crashing.

**Open:** with the GPU modules loaded and `/dev/mali0` present, starting the container still reset the phone (2026-10-15 02:35). Unproven whether that is a panic in a freshly loaded vendor module or init finding another reboot path; `/sys/fs/pstore` was empty afterwards because later `adb reboot bootloader` calls overwrote the reason. Next time, read pstore *before* any other reboot.

### 022 — The Android container runs in the HOST pid namespace (mali_kbase find_vpid bug) (2026-10-15)
**The bug that reset the phone on every container start is in `mali_kbase`, not in the modem, the
HALs or our module loading.** Caught by streaming `dmesg -w` off the phone during a start:

    CPU: 4 PID: 23217 Comm: gpu_probe   Hardware name: GS101 BLUEJAY MP 1.0
    Unable to handle kernel NULL pointer dereference at virtual address 0000000000000838
    pc : gpu_dvfs_kctx_init+0x50/0x1e8 [mali_kbase]
    Call trace: gpu_dvfs_kctx_init -> gpu_pixel_kctx_init -> kbasep_platform_context_init

Disassembling the device's own `/mnt/vendor_dlkm/lib/modules/mali_kbase.ko` (base `0x6f96c`) names
the faulting field exactly:

    +0x38  ldr  w0, [x9]          load the stored client pid
    +0x44  bl   find_get_pid      -> x19 = 0 (NULL)
    +0x48  mov  x8, x0            get_pid_task(NULL, ...) = NULL     <- lr
    +0x50  ldr  x9, [x8, #2104]   task->real_cred  (2104 = 0x838)    <- pc, faults
           ldr  w23, [x9, #4]     cred->uid

i.e. per-UID GPU metrics doing `uid = get_pid_task(find_get_pid(kctx->tgid))->real_cred->uid`
with **no NULL check**. `mali_kbase` does not import `__task_pid_nr_ns`, so it cannot be storing a
namespace-local pid — it stores the **global** `current->tgid`. But `find_get_pid()` is
`get_pid(find_vpid(nr))`, and `find_vpid()` resolves in `task_active_pid_ns(current)`. **A global
pid looked up namespace-relatively matches only in the init pid namespace.**

Proved with a 30-line kbase client (`KBASE_IOCTL_VERSION_CHECK` + `SET_FLAGS`, ioctl type `0x80`,
not `'K'` — the wrong type lands in kbase's pre-handshake `default:` and returns `EPERM`):
- host pid namespace → `VERSION_CHECK ok: 11.0`, `SET_FLAGS ok`, kctx created, phone fine;
- under `unshare --pid --fork` → the phone wedges (new `fork()`s hang, then watchdog reset).

**Decision: the Android container gets no pid namespace** — `lxc.namespace.clone = mnt uts net`,
superseding item 1 of DECISIONS 021. Nothing ever needed `pid`: upstream Droidian sets no
`lxc.namespace.clone` at all, and we only enumerated the namespaces to exclude `ipc`. Any container
process opening `/dev/mali0` hits this, so a private pid namespace makes the GPU unusable — this is
not a `gpu_probe` quirk to work around.

**Result:** container `State: RUNNING`, 479 processes, `getprop ro.product.device` = `bluejay`,
**~3.5 h continuous uptime with zero oopses** (71,945 streamed kernel lines, no `Unable to handle
kernel`). `gpu_probe` now runs instead of crashing the kernel; it is SIGKILLed by Android init after
~4.8 s as a slow oneshot, which is an ordinary userspace problem.

**Cost:** the container shares the host pid namespace, so Android processes are visible to (and
signalable from) the host and vice versa — recorded in `docs/SECURITY.md`. Also seen and *not* the
cause: `mali 1c500000.mali: _find_key: OPP table not found (-19)` at probe (Pixel DVFS takes its
frequency table from ECT — 848 MHz … 151 MHz — not from an OPP table), and `gpu_cooling` /
`mali_kbase` failing their first load pass on `cal_asv_*` / `pixel_mgm_slc_*` until `cmupmucal` and
`mali_pixel` are in, which the multi-pass loader (DECISIONS 020) already handles.

**If the pid namespace is ever wanted back**, the only real fix is building `mali_kbase` from
source (`google-modules/gpu`) with a NULL check, or storing/looking up the pid consistently.

### 023 — Mounting the real vendor must NOT hide Droidian's vendor overlay (2026-10-15)
With the container finally stable (DECISIONS 022), every vendor HAL was still crash-looping: ~40
services `restarting`, allocator and composer@2.4 SIGKILLed together every ~5 s. Cause, from logcat:

    F vndservicemanager: Check failed: selinux_status_open(true ) >= 0
    Abort message: 'Check failed: selinux_status_open(true ) >= 0 '

**This one was self-inflicted.** Droidian's `mount-android.sh:139` mounts `/usr/lib/droid-vendor-overlay`
over the container's `/vendor`; `lumen-android-prepare` then mounted the real `vendor_a` *on top of it*
(DECISIONS 021 item 3) and hid it. That overlay is not cosmetic — it carries
`etc/init/vndservicemanager.rc`, which differs from the stock vendor copy in two decisive ways:

1. it adds `setenv LD_PRELOAD /vendor/lib64/libselinux_stubs.so`. Without it `selinux_status_open()`
   fails, because selinuxfs is mounted on the **host** (`lsm: capability,selinux`) but not inside the
   container's mount namespace, so libselinux sees no SELinux. Every vendor HAL needs
   vndservicemanager for `/dev/vndbinder`, so all of them died with it.
2. it **drops** the stock rc's `onrestart class_restart main` / `hal` / `early_hal`. With the stock
   rc, vndservicemanager dying restarts every HAL class — that was the whole ~5 s crash loop, and
   why allocator and composer were always SIGKILLed in the same millisecond.

**Fix, both in `lumen-android-prepare`:**
- after mounting `vendor_a`, re-apply Droidian's overlay on top with the same command Droidian uses
  (`lowerdir=/usr/lib/droid-vendor-overlay:$ROOTFS/vendor`, mounted at `$ROOTFS/vendor`; the lowerdir
  is resolved before the mount shadows it). The modem rc shadowing (021/022) must run **after** this,
  because overlayfs resolves its lowerdirs in the underlying filesystem and ignores bind mounts on
  paths inside them.
- Droidian packages `lib64/libselinux_stubs.so` as a **0-byte placeholder**; the GSI carries the real
  ~31 KB library. `LD_PRELOAD` of an empty file does nothing, so bind
  `/android/system/lib64/libselinux_stubs.so` over the overlay's copy — on the final path, for the
  same overlayfs reason.

**Result, measured on a clean boot:**

    init.svc.vndservicemanager            running
    init.svc.vendor.graphics.allocator-default  running
    init.svc.vendor.hwcomposer-2-4        running
    19 services running, 0 restarting     (was 0 running, ~40 restarting)
    android.hardware.graphics.composer@2.1/2.2/2.3/2.4::IComposer/default  registered (lshal)
    android.hardware.graphics.allocator.IAllocator/default                 registered (AIDL)
    0 kernel oopses

**Lesson:** before shadowing a Droidian mount, check what Droidian put there. `milestone.txt` already
noted this overlay "drops libselinux_stubs.so — fine for bring-up, revisit for HALs"; that deferral
cost a session of chasing the HALs.

### 024 — Host-side libhybris needs the real vendor and vendor-first library order (2026-10-15)
With the HALs up (023), the first hybris client test still failed. Two separate causes, both fixed in
`lumen-android-prepare`, plus one open problem.

1. **`/android` and `/var/lib/lxc/android/rootfs` are two separate mounts of the same filesystem**
   (both `stat` as dev:inode `1800:2`), so mounts made under one do not propagate to the other.
   Everything prepare mounts lands under `$ROOTFS/vendor` (dev `41:2`), while host-side libhybris
   resolves `/vendor` → `/android/vendor` and saw the bare directory (`1800:1630`). So
   `hw_get_module()` could not find `/vendor/lib64/hw/hwcomposer.gs101.so` and `test_hwcomposer`
   aborted in `create_hwcomposer_window()` on `assert(err == 0)`.
   **Fix:** also bind `$ROOTFS/vendor` at `/android/vendor`.

2. **Vendor libraries must precede the GSI's system libraries** in `HYBRIS_LD_LIBRARY_PATH`. The
   device's vendor libs are newer than the API-36 GSI's system copies: only `/vendor/lib64/libc++.so`
   exports `std::__1::__hash_memory`, so with system first `libexynosdisplay.so` failed with
   `cannot locate symbol "_ZNSt3__113__hash_memoryEPKvm"`. Android 15+ dropped VNDK, so vendor libs
   expect their own copies. Order is now
   `apex bionic : /vendor/lib64 : /odm/lib64 : /android/system/lib64 : vndk-sp`.

**Still open — hwcomposer via libhybris does not work on bluejay.** With both fixed, `test_hwcomposer`
loads the HAL and then dies with **SIGBUS** inside it. `hwcomposer.gs101.so` is an **HWC2** module
(`exynos_createLayer(hwc2_device*, ...)`, `exynos_acceptDisplayChanges(hwc2_device*, ...)`), and
Droidian's adaptation here is `adaptation-hybris-api33` against an API-36 vendor whose composer is an
AIDL/HIDL service. Freeing the DPU first (`ctl.stop vendor.hwcomposer-2-4`) does not change it, so it
is not a contention problem.

**Consequence for the shell (relevant to DECISIONS 008):** do not count on a hybris hwcomposer path.
Milestone 9 already rendered the shell through `eglfs_kms` on `exynos-drm` directly, which is also
what Droidian's own phoc does on DRM-capable ports; the open defect there is the skew and the
`exynos_crtc_atomic_check: plane-less update is detected` blanking, which `modetest` reproduces. Fix
the DRM/KMS path rather than the hybris composer path, and keep the Android container for the
non-graphics HALs.

### 025 — The container stays off at boot via a STUB unit, and Android's udev rules are required (2026-10-15)
Three things learned while bringing up Droidian's own Phosh as the Stage 2 bring-up shell.

**1. `lxc@android` must be a stub, not masked and not enabled.** DECISIONS 021 masked it. That is too
much: six units `Require=` it — `android-service@*` (which `phosh` `BindsTo=`), `android_boot_completed`,
`droidian-lmk-disable`, `droidian-wcnss-enable`, `droidian_boot_completed`, `mtp-configfs@rndis` — so
masking makes phosh unstartable. Unmasking is worse: those units pull the container **at boot**, a HAL
fails fatally, Android init reboots the host, and because our `boot` partition is stock the fallback
lands in Android recovery. Measured the hard way: unmasking produced a reboot-to-recovery loop, one
`fastboot boot` per attempt, until `lxc@android` was re-masked inside the ~20 s window after SSH came up.
Resetting the dependency with an empty `Requires=` in a drop-in did **not** work (packaged instance
drop-ins sort later and win). **Decision:** ship a no-op stub unit
(`rootfs/overlay/etc/systemd/system/lxc@android.service`, `ExecStart=/bin/true`, enabled) that shadows
Droidian's and satisfies every dependent without starting anything — the approach in Droidian's own
porting guide. The container is still started by hand after `lumen-android-prepare`.

**2. Android's ueventd udev rules are not optional.** Phosh and our shell run as the unprivileged
`droidian` user, so `/dev` needs the ownership and modes Android's `ueventd` applies — notably
`mali0 system system 0666`. Generating them from
`$ROOTFS/{system/etc,vendor/etc}/ueventd*.rc` (Droidian's porting guide does this by hand) took the
container from **19 services running to 77**. `lumen-android-prepare` now generates
`/etc/udev/rules.d/70-lumen-android.rules` (166 rules) and re-triggers udev, because only at that
point is the real vendor mounted. Note the generator emits `KERNEL=="dri/*"`, which udev cannot match
(KERNEL is a kernel name, not a path); `droidian` is in `video`/`render` so DRM nodes work anyway.

**3. Bind bionic at `/apex/com.android.runtime`, do not rely on `HYBRIS_LD_LIBRARY_PATH`.** apexd never
activates that apex (DECISIONS 021), and `environment.d` does not reach systemd system units, so
Droidian's `waitforservice` and `phoc` died with "failed to load bionic libc.so". Bind-mounting the
extracted payload at the path hybris searches by default fixes every client with no environment at
all (`getprop ro.hardware` → `bluejay` with the variable unset). The variable is still set
system-wide via `/etc/systemd/system.conf.d/10-lumen-hybris.conf` purely for the vendor-first order
of DECISIONS 024.

**Where the display stands (updates DECISIONS 008 and 024).** With the above, Droidian's phoc gets
**much** further than expected — the hybris hwcomposer path genuinely works:

    backend/hwcomposer/hwcomposer2.c:247  width: 1080, height: 2400, refresh: 16666667, dpiX: 428.6
    backend/hwcomposer/output.c:254       wlr_hwcomposer_add_output 1080x2400 refresh=59999
    render/egl.c:444                      EGL vendor: Android
    render/gles2/renderer.c:846-848       OpenGL ES 3.2 v1.r54p1 / ARM / Mali-G78
    render/gles2/renderer.c:852           EGL_EXT_image_dma_buf_import not supported
                                          free(): invalid pointer   <- SIGABRT

So the HWC2 composer opens the real panel at the right mode and libhybris EGL gives GLES 3.2 on the
Mali-G78. phoc then aborts on a heap error in wlroots' GLES2 renderer init, immediately after it
notes dmabuf import is missing (hybris EGL offers `EGL_HYBRIS_native_buffer2` instead). With
`WLR_RENDERER=pixman` phoc stays up (`phosh: active`, no crash loop) but logs
`wlr_renderer_swap_buffers failed` every frame — the hwcomposer output path needs the EGL renderer.
**Next:** fix/patch the wlroots GLES2 renderer init for hybris EGL (phoc 0.47 here), which is the one
remaining blocker between us and a lit panel. Note this contradicts 024's guess that the hybris
composer was a dead end: libhybris's own `test_hwcomposer` SIGBUSes, but phoc's HWC2 backend works.

### 026 — Why phoc cannot render through hybris on bluejay: Mali's EGL has no dmabuf import (2026-10-15)
Chasing the `free(): invalid pointer` crash in phoc's GLES2 renderer init ended somewhere more
fundamental. Two measurements settle it.

**1. ARM Mali's Android EGL does not export `EGL_EXT_image_dma_buf_import`.** From phoc's own log of
the display extensions: `EGL_EXT_image_dma_buf_import` and `..._modifiers` are **absent**, while
`EGL_HYBRIS_native_buffer2`, `EGL_ANDROID_image_native_buffer` and `EGL_WL_bind_wayland_display` are
present.

**2. wlroots hard-requires it.** `wlr_gles2_renderer_create()` in wlroots 0.17.4:

    if (!renderer->egl->exts.EXT_image_dma_buf_import) {
        wlr_log(WLR_ERROR, "EGL_EXT_image_dma_buf_import not supported");
        free(renderer);
        return NULL;
    }

So the log line we were treating as a warning is a **bail-out**: the renderer is never created, and
fixing the bad `free()` would gain nothing. This is also why Droidian works on Qualcomm ports and not
here — Adreno's Android EGL exports dmabuf import, Mali's does not. Droidian's wlroots has hybris
gralloc in the *backend* (`hybris_gralloc_allocate`, `hybris_gralloc_import_buffer`) but its
*renderer* still demands dmabuf import. This is the `wlroots.patch` that postmarketOS's Halium MR
mentions having dropped "because it broke the build".

**The crash itself is a second, independent bug: allocators are mixed across the hybris boundary.**
A 100-line window-less reproducer (no wlroots, no hwcomposer window, `EGL_PLATFORM=hwcomposer`,
pbuffer surface) gets `GL_RENDERER=Mali-G78`, `OpenGL ES 3.2 v1.r54p1`, compiles both shaders, and
then aborts inside `glLinkProgram` with `free(): invalid pointer`. gdb on phoc's core puts the
calling frame inside `/android/vendor/lib64/egl/libGLES_mali.so`. So the Mali driver frees a pointer
glibc did not allocate — bionic/glibc malloc mixing, which matters for *any* hybris GL client,
including our own shell if it ever uses hybris EGL.

**Decision: do not pursue the hybris composer path for the shell.** Two routes remain, in order of
cost:
1. **DRM/KMS + Mesa.** Mesa is installed with `panfrost_dri.so`, `panthor_dri.so` and
   `kms_swrast_dri.so`, and Mesa EGL does support dmabuf import, so wlroots' renderer initialises.
   Note `renderD128` belongs to **exynos-drm**, not a Mali render node, so Mesa will fall back to
   `kms_swrast` (software) unless panfrost/panthor is wired to the GPU — the vendor `mali_kbase`
   owns it, and panfrost cannot share that. Expect software rendering, which is still enough for
   first light and for validating the display pipeline.
2. **Patch wlroots** to create EGLImages via `EGL_HYBRIS_native_buffer2` instead of dmabuf import,
   plus fix the allocator mixing. That is the only way to get GPU-accelerated phoc here, and it is a
   real porting job.

**Open obstacle for route 1:** something already holds DRM master on `/dev/dri/card0` — phoc's DRM
backend fails with `Could not take device: Device or resource busy` / `Found 0 GPUs`. The Android
composer HAL is the likely holder (stop `android-service@hwcomposer.service`, not just the container
service), since the container must not own the display if the host compositor is to drive it.

**Correction and the better route (same day, after more measurement).** Two things above need
amending:

- **`QT_QPA_EGLFS_KMS_ATOMIC=1` removes the DPU's `plane-less update is detected` rejection.**
  `shell/spike-qtwayland/run-on-phone.sh` (and `run-shell.sh` on device) default the atomic flag to
  **0**, and Qt logs "Atomic reported as supported / Atomic disabled". With it set to 1 the counter
  is exactly **0** plane-less messages (measured against a cleared ring buffer, idle and with the
  shell running), and the DPU logs only a normal `update decon bts for mode: 1080x2400x60`. Every
  plane-less message we had blamed on our shell since milestone 9 came from the non-atomic path and
  from phoc's failed starts. **Make atomic the default in the launcher.**
- **wlroots' DRM backend proves the display hardware is fine**: `Found 1 GPUs`, DRM backend on
  `/dev/dri/card0 (exynos)`, `Found 2 DRM CRTCs`, `Found 6 DRM planes`. It is blocked only on
  becoming DRM master (`libseat` builtin backend, `Permission denied` as the `droidian` user,
  `Device or resource busy` as root while another master lingers) and then `Failed to create
  allocator`.

**So the ranked plan is:**
1. **Qt + DRM/KMS atomic, with no hybris in the graphics path** — this is what Lumen ships, since our
   shell *is* the compositor (DECISIONS 008). It sidesteps the missing EGL extension, the Mali blob's
   allocator bug, and any wlroots patching. Known remaining gaps: Mesa cannot drive the Mali
   (`DRI2: failed to create screen`; `panfrost_dri.so`/`panthor_dri.so` exist but `mali_kbase` owns
   the GPU), so we are on software rendering; and Mesa has no `EGL_WL_bind_wayland_display`, so
   Wayland clients fall back to shm (`QT_WAYLAND_HARDWARE_INTEGRATION=shm-emulation-server`) — note
   hybris EGL *does* expose that extension, which is the long-term argument for hybris EGL.
2. **GPU acceleration later**, by either a Qt 6 hwcomposer/hybris QPA or DECISIONS 008's recorded Mir
   fallback (Mir on libhybris is proven by Lomiri). Both require fixing the Mali/hybris allocator
   mixing first, since it is in the vendor blob path and would hit our shell too.
3. **Patching Droidian's wlroots Android renderer is validation only** — useful to get stock Phosh up
   as a Stage 2 hardware check, but throwaway for Lumen. Do not spend the time unless Phosh is wanted.

### 027 — The display works: three DPU defects fixed, one colour defect open (2026-10-15)
Milestone 9 left the panel "skewed, and blanking after a moment", and DECISIONS 024/025 guessed the
hybris composer was the way out. Wrong: the DRM/KMS path works once the DPU is described the way it
actually behaves. **Our shell now renders on the phone** — tiles, clock, straight geometry, true
black background. Three independent defects, each proven on device.

**1. Atomic modesetting is mandatory.** On the legacy path Google's driver rejects every commit with
`exynos_crtc_atomic_check: plane-less update is detected, mask=0x00000000` and the CRTC never gets a
plane, so nothing is scanned out. `modetest` does the same, legacy *and* `-s` atomic, so this was
never a Qt bug. With `QT_QPA_EGLFS_KMS_ATOMIC=1` the rejection count is exactly **0** measured
against a cleared ring buffer, `decon_enable` fires, and the plane carries the FB
(`plane48: crtc=163 fb=196`). Our launchers defaulted the flag to **0**, which is why every message
since milestone 9 blamed the hardware.

**2. The blanking was panel self-refresh.** With the pipeline up, the CRTC still read
`enable=1 active=0 self_refresh_active=1` and `DPP #0 (off)`: the DPU hibernates when the compositor
goes idle, and the panel goes dark a moment after the first frame. `echo 0 >
/sys/devices/platform/1c300000.drmdecon/hibernation` gives `active=1 self_refresh_active=0` and
`DPP #0` on. (`panel_idle` and `idle_delay_ms` were already 0; `hibernation` is the one that matters.)

**3. The skew was the framebuffer pitch.** The DPP walks rows at `fb width * 4` and **ignores
`pitches[0]`**. The kernel's own dumb allocator gives pitch **4320** for 1080 wide (zero padding),
but Mesa/llvmpipe pads to **4352** (a 1088-wide row), so every row drifted 8 px. Proven with a
controlled A/B (`tools-drm-pitch-ab.c`): the same pattern at pitch 4320 renders clean, at pitch 4352
it shears exactly like the shell did. **Fix:** declare the FB `pitch/4` wide (1088) and let the
plane's `SRC_W` crop back to 1080 — which is precisely what Android's gralloc + hwcomposer do.

**Also: the DPP reads pixel bytes in reverse.** With XR24 declared, five solid colours mapped as
black→blue, red→cyan, green→magenta, blue→blue, white→white: that is exactly `displayed(R,G,B) =
(byte1, byte2, byte3)`, i.e. the hardware wants `[A][R][G][B]` while XRGB8888 sits in memory as
`[B][G][R][X]`. Declaring the byte-reversed fourcc (**BA24**, advertised by the plane) with ordinary
XRGB pixels gives correct black, red, green, blue and white from a raw KMS client. Ruled out stale
**DQE** state from Android's composer HAL by reproducing it on a clean boot with the container never
started.

1, 2 and the FB rewrites are in `shell/spike-qtwayland/run-on-phone.sh` +
`shell/spike-qtwayland/lumen-drm-shim.c` (an `LD_PRELOAD` on `drmModeAddFB2`, so no Qt rebuild).

**UPDATE (same day): the colour defect is now sharply characterised, and five hypotheses are dead.**

*What is correct:* pure primaries at every level tested (255, 128, 64), the secondaries
(yellow/cyan/magenta), black, white and grey128 — i.e. the corners of the RGB cube and the neutral
axis. *What is wrong:* every colour whose three channels all differ. Measured with a 24-patch grid
(`tools-drm-grid.c`), declared BA24, ordinary XRGB pixels:

    #0050ef -> green     #ef5000 -> green     #50ef00 -> red     #00ef50 -> blue
    grey32  -> white     grey16  -> white     (but grey128 -> light grey, black -> black)

*Eliminated, each tested on device:*
1. **Channel order / byte order.** All eight 32bpp fourccs the plane advertises (XR24, AR24, XB24,
   AB24, RA24, RX24, BA24, BX24) were swept in one run (`tools-drm-fmtsweep.c`). None renders the
   four mixed colours correctly. A permutation also cannot be the answer in principle: a permutation
   that maps the primaries to themselves is the identity, and the primaries *are* correct.
2. **10-bit misinterpretation.** The "XR24 is read as A2B10G10R10" model fits all five solid colours
   (black→blue, red→cyan, green→magenta, blue→blue, white→white) but is still wrong: feeding genuine
   AB30-packed pixels with XR24 declared gives pure blue→cyan and pure red→purple. Note the earlier
   test of this was invalid — phosh was holding DRM master at the time.
3. **The DQE colour pipeline.** `/sys/kernel/debug/dri/0/crtc-0/dqe/force_disabled=Y`, applied
   *before* the commit (applying it after changes nothing, since the frame is already composed),
   makes no difference. Its `cgc`, `degamma`, `regamma`, `gamma_matrix` and `linear_matrix` all read
   empty.
4. **Android dataspace properties.** The plane exposes `standard`, `transfer` and `range`, all
   sitting at **Unspecified** because nothing in a bare KMS path sets them. Setting
   BT709 / sRGB / Full via `DRM_IOCTL_MODE_OBJ_SETPROPERTY` succeeds and changes nothing.
5. **Stale state from Android's composer HAL.** Reproduced on a clean boot with the container never
   started.

*Next step, and the reason to stop guessing:* capture the composed output through the **Writeback
connector** (`card0-Writeback-1`) that this driver exposes. That yields exact input→output pairs
instead of judging colours in photographs, which is what every hypothesis above died of. With a few
dozen measured pairs the transform can be solved directly — or compensated for with a LUT if it
turns out not to be invertible in closed form.

**OPEN — the accent renders green.** With the shim the shell has a true black background and white
text, but the blue accent `#0050ef` comes out green. This is *not* bad pixel data: reading Qt's own
scanout buffer back through a PRIME export (`tools-lumen-dump-shim.c`) the tile pixel is
`b0=ef b1=50 b2=00 b3=ff` — ordinary XRGB8888, the same layout `tools-drm-solid.c` writes. And that
tool, with the *same* declared fourcc, width, pitch, `modifier=0` and crop, renders red/green/blue
correctly. So neither the pixels nor the FB description explain it. Remaining suspects, in order:
the plane's `color-encoding=ITU-R BT.601 YCbCr` / `color-range=YCbCr limited range` properties being
applied on the atomic path but not the legacy one; and atomic-vs-legacy plane programming generally.
Next step is to stop comparing photographs and capture the composed output digitally through the
**Writeback connector** the driver exposes (`card0-Writeback-1`), which makes this an exact
measurement. Note `BA24` and `RA24` behave identically, so the fourcc's channel order is not a lever
— the driver maps several fourccs onto one hardware layout.

**Method note:** a true black frame and a dead panel are indistinguishable on OLED. Always confirm a
colour result with a non-black frame.

### 028 — The colour defect is NOT in the DPU: writeback proves the composition is byte-perfect (2026-10-15)
After five hypotheses died (DECISIONS 027), the measurement that should have come first: this driver
exposes a **writeback connector** (`card0-Writeback-1`, connector 158) which captures the *composed*
frame into a buffer we can read numerically. `tools-drm-writeback.c` does the full atomic path by
hand — client caps (`UNIVERSAL_PLANES`, `ATOMIC`, `WRITEBACK_CONNECTORS`), property lookup by name,
a mode blob, one `DRM_IOCTL_MODE_ATOMIC` with `WRITEBACK_FB_ID` + `WRITEBACK_OUT_FENCE_PTR`, then
waits on the fence.

**Every patch comes back byte-for-byte correct**, including the ones the panel renders wrongly:

    written                         captured by writeback
    #0050ef   0, 80,239             b0=00 b1=50 b2=ef      exact
    grey32   32, 32, 32             b0=20 b1=20 b2=20      exact
    grey16   16, 16, 16             b0=10 b1=10 b2=10      exact
    paleblue 200,200,255            b0=c8 b1=c8 b2=ff      exact

and this is a real composition, not a copy: the source was **BA24, 1088 wide**, the capture is
**RA24, 1080 wide**, so the DPP read the buffer, converted the format and cropped — all correctly.

**Therefore the DPP, the plane programming and the framebuffer description are all innocent.** Every
hypothesis in 027 was aimed at the wrong stage, which is exactly why none of them moved the needle,
and why models fitted to five photographed colours kept dying on the sixth.

**The corruption is downstream of the writeback tap: DECON → DSIM → panel.** The DQE is also ruled
out properly now — the full debugfs tree (`dqe/*/dump`) reports **every block off**: gamma matrix,
linear matrix, degamma, regamma, cgc, atc. That is why `force_disabled` changed nothing; it was
already bypassed.

**What remains, for next session:**
- the DSI link configuration (pixel format / bit depth / DSC) between DECON and the panel;
- the panel's own state. `panel-samsung-s6e3fc3_6a` exposes `gamma` (empty), `power_mode` (`0x1c`),
  `panel_extinfo` (`8a80000c`), `serial_number`, but no colour-mode knob, and connector 190 has no
  colour-management property either — only `hdr_formats`, `brightness_level`,
  `brightness_capability`. So whatever selects the panel's colour behaviour is not a DRM property.
- **The strongest lead: diff against Android.** Stock Android drives this same panel with the same
  vendor modules and renders correctly, so the delta is whatever the composer HAL does to the panel
  that we do not — most likely DCS commands at enable, or a DSI/DSC parameter. Capturing the DSI
  configuration under Android and under Lumen and comparing is the obvious next measurement.

**Method note worth keeping:** the writeback connector is invisible until the client sets
`DRM_CLIENT_CAP_WRITEBACK_CONNECTORS` (which is why `modetest` never lists it), and it accepts only
`RA24` and `NV12` here — committing an XR24 destination fails with a bare `EINVAL` and no kernel
message.

### 029 — Colour is fixed, and charging needed the input limit raised by hand (2026-10-15)
**The colour defect is gone, and the fix is nothing new.** With the three fixes of DECISIONS 027
(atomic modesetting, decon hibernation off, and the shim's framebuffer width + BA24 fourcc), a
**cold boot straight into the shell renders correctly**: black background, white text, and the
`#0050ef` accent blue. Verified on a fresh boot with no writeback or test tool run beforehand.

So the "mixed colours are wrong" behaviour that survived five hypotheses was **transient hardware
state**, left behind by the legacy `SETCRTC`/`SETPLANE` programming the diagnostic tools had been
doing all session — not a property of the pipeline. DECISIONS 028's writeback measurement was what
made that conclusion safe: it proved the composition was byte-perfect, so the fault had to be in the
panel-stage configuration, and a clean boot clears it. The lesson is the one 028 already states —
measure the stage before theorising about it; every model fitted to photographed colours was
describing a stale state rather than a transform.

**The real root cause of the whole colour saga: wlroots programs a gamma LUT.** With phoc running,
the DQE dump shows `regamma on` while every other block is off — wlroots sets a `GAMMA_LUT`, the DPU
applies it in its regamma block, and gets it wrong. Our Qt shell never touches gamma, which is why it
renders correctly. **And regamma stays enabled in hardware after phoc exits**, so a shell started
after a phosh session inherits the corruption. That is why the bug appeared to come and go for no
reason, why a cold boot was clean, and why every model fitted to one session's photographs died in
the next — they were describing poisoned state, not a transform.

It also retro-explains the "DQE is eliminated" result in 027: at that moment every block really was
off, so `force_disabled` had nothing to disable. The measurement was right; the state it was taken in
was not.

**Mitigation, both ways round:** `run-on-phone.sh` writes `Y` to
`/sys/kernel/debug/dri/0/crtc-0/dqe/force_disabled` before starting the shell (so a previous phoc run
cannot poison us), and a `phosh.service` drop-in does the same via `ExecStartPost` (so phosh itself
renders correctly). The proper fix is to stop wlroots setting gamma at all — a phoc/wlroots patch, or
disabling the gsd colour plugin — rather than leaning on a debugfs toggle.

**Charging: the phone discharges on USB unless the limit is raised.** Nothing on Lumen negotiates
USB-PD, because that is Android's Type-C power HAL, so the charger sits at the USB default:

    /sys/class/power_supply/main-charger/current_max = 100000   (100 mA)
    battery current_now = -386250 uA, status "Not charging"     (panel at brightness 4095)

Writing a higher limit fixes it immediately:

    echo 1500000 > /sys/class/power_supply/main-charger/current_max
    -> current_now = +970937 uA, status "Charging"   (+603750 uA with phosh running)

`usb/current_max` is read-only (0444); `main-charger/current_max` is the writable one. Worth doing at
the start of any long session — the panel at full brightness outdraws a 100 mA supply, and the phone
will flatten while apparently plugged in.

### 030 — Apps need a desktop identity, software buffers and a scaled output (2026-10-15)

**Context.** The shell ran, but no app did. Settings did nothing at all, Epiphany dumped core, and
the apps that did appear came up in their desktop layout, not their phone one.

**Findings, all measured on device.**

1. `gnome-control-center` exits immediately with *"Running gnome-control-center is only supported
   under GNOME and Unity"* unless `XDG_CURRENT_DESKTOP` names a desktop. The shell now sets
   `XDG_CURRENT_DESKTOP=GNOME` (and `XDG_SESSION_TYPE=wayland`) for every app it starts.
2. **Clients must render into shm, not GL.** The compositor runs on LLVMpipe, which offers no
   `EGL_WL_bind_wayland_display` and cannot import dmabuf, so a client that renders through GL
   commits a buffer we cannot read: it connects, never presents a frame, and the shell has nothing to
   reveal. Mesa's dri2 probe also fails outright on this device (`egl: failed to create dri2
   screen`), which is what killed Epiphany. Apps get `GSK_RENDERER=cairo`,
   `LIBGL_ALWAYS_SOFTWARE=1`, `GALLIUM_DRIVER=llvmpipe`, `WEBKIT_DISABLE_DMABUF_RENDERER=1`,
   `MOZ_ACCELERATED=0` and `MOZ_ENABLE_WAYLAND=1`.
3. **The output must advertise scale 2.** The panel is 1080x2400 real pixels; at scale 1 a client is
   told it has a 1080-wide logical display, which libadwaita reads as a tablet. 1080/2 = 540 dp sits
   under libadwaita's 600 dp breakpoint, so apps pick their phone layout — this is exactly what Phosh
   was doing differently. The shell renders at `QT_SCALE_FACTOR=2` and sets the same scale on the
   `WaylandOutput`, so apps still render at native resolution.
4. The shell's splash timeout (8 s) expired before a cold GTK app drew, which sent the user home and
   left the app parked in recents. It is 40 s now. Note that a 25 s Settings launch was **not**
   rendering: `cc-wwan-panel` blocks on a `org.freedesktop.ModemManager1` D-Bus activation that times
   out. With that aside, Text Editor is visible ~400 ms after the tap, on software rendering.
5. The KMS pitch shim is `LD_PRELOAD`ed into the shell and was being inherited by every app; clients
   have no business with it, so it is removed from their environment.

### 031 — The shell draws its own keyboard, because Qt never wires text-input v3 to its input method (2026-10-15)

**Context.** CLAUDE.md allowed either Qt Virtual Keyboard inside the shell or Squeekboard, if the
compositor could offer the protocols. Neither worked as shipped.

- **Squeekboard / phosh-osk-stub are out:** they are clients of wlroots' `input-method-v2` +
  `virtual-keyboard-v1`, which Qt's compositor does not implement. (Only `phosh-osk-stub` is on the
  image; Squeekboard is not even installed.)
- **Qt's own path is broken for GTK apps.** Qt implements `zwp_text_input_v3`, but
  `QWaylandInputMethodControl` — the object `QWaylandQuickItem` and Qt Virtual Keyboard follow — is
  driven by text-input **v2** only. GTK speaks v3 and nothing else. Measured: the client binds
  `zwp_text_input_manager_v3`, the compositor sends `enter`, the client sends `enable` + `commit`
  fourteen times, keyboard focus reaches the surface, the control object exists — and its `enabled`
  property stays `0`. Qt's compositor only advertises these protocols at all once
  `TextInputManagerV3`/`TextInputManager` are instantiated in QML; by default a client sees no
  text-input global and never asks for a keyboard.

**Decision.** The shell owns the keyboard end to end (`shell/spike-qtwayland/Keyboard.qml`):

- **When to show it:** `QWaylandTextInputV3` does emit `surfaceEnabled`/`surfaceDisabled`. None of
  its symbols are exported from `libQt6WaylandCompositor`, so the object is located by class name and
  connected through the meta-object (string-based `connect`, `property()` reads). It has no QObject
  parent — a Qt compositor extension records only its container — so it is found in the seat's
  `extensions()` list, and Qt creates it lazily on the client's first `get_text_input`, so the lookup
  retries once a second until it appears.
- **How to type:** the keyboard synthesises key events on the seat
  (`sendUnicodeKeyPressEvent`/`sendKeyEvent`), so the client receives ordinary `wl_keyboard` input
  and none of Qt's input-method plumbing is in the path.

**Consequences.** No dependency on Qt Virtual Keyboard (whose built-in style's SVG assets will not
even decode without QtSvg), and the keyboard is ours to style in the tile design language. The cost
is that we get key events, not input-method composition: no preedit, no candidate list, so CJK and
prediction will need the real text-input path later. Revisit if Qt wires v3 into
`QWaylandInputMethodControl` upstream.

### 032 — Popups must be left to Qt, and a popup with no item kills the client (2026-10-15)

A client popup with no compositor-side item is never configured, so the client is killed with
`Error 71 (Protocol error)` on its first commit — and the compositor then follows it with a SIGSEGV.
GTK's touch text handle (the blue droplet on a text caret) is a popup, so this fired on **every tap
in a text field** and is what kept closing Text Editor, with two `lumen-shell-spike` core dumps to
match. `autoCreatePopupItems` on the app's `ShellSurfaceItem` makes Qt create popup items itself;
creating them by hand *as well* gives one surface two items. The `XdgShell.onPopupCreated` hook is
kept for logging only. GTK also reports *"Compositor doesn't support moving popups, relying on
remapping"* — Qt does not implement `xdg_popup.reposition`, so popups are destroyed and recreated as
they move; that is survivable, but it is why `xdg_popup_destroy` "Not implemented" appears in the log.

### 033 — The shell owns notifications, the status bar and the lock screen (2026-10-15)

**Notifications.** Nothing on the image provided `org.freedesktop.Notifications` — GTK apps logged
*"The name org.freedesktop.Notifications was not provided by any .service files"* and dropped every
notification. The shell now owns that name on the app session bus (`shell/spike-qtwayland/shellservices.h`),
because the shell is the only thing that can draw over an app, and because CLAUDE.md requires tile and
notification content to come from system sources rather than app-side code. A new notification slides
down as a banner; the top edge drags down the panel (clock, date, battery, quick actions, the list).
`transient` hints are shown but not kept, per the spec.

**The status bar and the hole punch.** The 6a's front camera is a hole punch in the middle of the top
edge, so the top 28 dp is the status bar's: the clock sits left of the camera, power state right of
it, nothing in the middle, and apps are maximized to the area below it.

**The power key and the lock screen.** The power key reaches nothing else on this image — it never
reached phoc either, which is why a blanked screen could not be woken under phosh — so the shell
takes it with an application-wide event filter: press blanks the panel via `bl_power` (brightness
alone leaves the panel lit) and locks, press again wakes to the lock screen. Unlocking authenticates
the **account password** through PAM, so the shell stores no secret of its own; built without PAM it
refuses to lock rather than pretend to. See `docs/SECURITY.md`.

### 034 — Qt never clears a wl_surface's role, which killed every GTK app that opened a popup (2026-10-15)

**Symptom.** Apps died constantly: menus, dropdowns, the Wi-Fi list in Settings, and every tap in a
text field (GTK's touch text handle is a popup). The shell survived but the app was gone, and twice
it took the compositor with it.

**Measurement.** Reproduced deterministically with a 20-line GTK4 client that pops a popover up and
down on a timer (`shell/spike-qtwayland/tools-popup-cycle.py`). It dies on the second popup, and
`WAYLAND_DEBUG=1` gives the exact cause:

    wl_display#1.error(xdg_wm_base#16, 0, "wl_surface@28, already has role xdg_popup")
    Gdk-Message: Error 71 (Protocol error) dispatching to Wayland display.

GTK reuses one `wl_surface` for successive popovers: it destroys the `xdg_popup` and the
`xdg_surface`, then calls `get_xdg_surface` on the same `wl_surface` again. Qt refuses that, because
`QWaylandXdgShellPrivate::xdg_wm_base_get_xdg_surface` rejects any surface whose role is set — and Qt
never clears the role:

    void QWaylandXdgPopupPrivate::xdg_popup_destroy(Resource *resource)
    {
        qWarning() << Q_FUNC_INFO << "Not implemented"; //TODO
    }

`QWaylandSurface::setRole()` only ever assigns; nothing resets `QWaylandSurfacePrivate::role`.
wlroots and mutter both tie the role to the role object's lifetime, so GTK works everywhere else.

Two related Qt limitations came out of the same reading: the shell global is created as
`d->init(compositor->display(), 1)` — **xdg-shell version 1** — so GTK cannot use
`xdg_popup.reposition` (version 3) and reports *"Compositor doesn't support moving popups, relying on
remapping"*, which is what makes it destroy and recreate popups so often in the first place; and
`xdg_popup_grab` is also an unimplemented stub, so popups have no grab.

**Decision.** The shell clears the role itself when an xdg_surface is destroyed (`SurfaceRoleFix` in
`shellservices.h`, hooked from `XdgShell.onToplevelCreated`/`onPopupCreated`). That needs one private
member, `QWaylandSurfacePrivate::role`, so:

- `qt6-wayland-private-dev` and `qt6-base-private-dev` must be installed at **exactly** the versions
  of `libqt6waylandcompositor6` (6.8.2-4) and `libqt6core6t64` (6.8.2+dfsg-9). Debian ships those
  headers without a CMake package, so `CMakeLists.txt` derives the private include directories from
  the public ones and fails the build with a clear message if they are missing.
- Private API is version-locked by nature: a Qt upgrade must be treated as a port, and this is the
  first thing to re-test.

**Alternative considered:** patching qtwayland (implement `xdg_popup_destroy`, raise the global to
version 3, implement `reposition`) and shipping it in `/opt`. That is the better long-term answer and
the right thing to send upstream, but it means carrying a Qt fork for a four-line behaviour fix; the
private-member route needs no rebuild. Revisit if we end up needing `reposition` or popup grabs.

**Verified:** 10 popover cycles, 0 protocol errors (it died on cycle 3 before), compositor alive.

### 035 — Firefox ignores wl_touch, so the shell drives it with a pointer (2026-10-15)

**Measurement, not guesswork.** Two tools were written to settle this without a finger on the glass:
`tools-uinput-touch.c` (a uinput virtual touchscreen, pointer and keyboard, so input goes through the
real path: evdev → libinput → Qt → hit test → client) and a screenshot-on-demand hook in the shell
(`ScreenGrabber`, `LUMEN_SPIKE_SHOT_WATCH`). With those:

- Firefox **receives** a complete, correctly placed touch sequence: `down`/`motion`/`up`, each
  followed by `frame`, at the logical coordinates of the element being tapped, on its toplevel
  surface. It also receives `wl_keyboard.enter` and `zwp_text_input_v3.enter`.
- Tapping a button changes nothing on screen; the screenshot is byte-identical apart from the clock.
- A **pointer click at the same coordinates works** (the page responded immediately).
- Disabling APZ (`layers.async-pan-zoom.enabled=false`) changes nothing, so it is not APZ waiting on
  a GPU.

Nothing on our side is missing, so rather than ship an unusable browser, the shell translates input
for quirked clients the way a touchpad does: a tap becomes a pointer click, a drag becomes
scroll-wheel events (`PointerFromTouch` in `shellservices.h`, driven by a `MouseArea` over the app's
item; `comp.pointerOnlyApps` holds the list). Verified on en.wikipedia.org: a drag scrolls the page,
a tap follows a link.

**Cost and exit.** This is a per-app quirk list, which is a maintenance burden and the kind of thing
that rots. It is contained in two places (the list and the MouseArea), it only affects apps on the
list, and it should be removed if Firefox's Wayland touch handling starts working -- the test is the
one above: inject a tap with `lumen-touch tap X Y` and compare screenshots.

Firefox also needs phone prefs (`/usr/lib/firefox/defaults/pref/lumen-mobile.js` and the profile's
`user.js`): a mobile user agent, so pages are not laid out for a desktop at 540 CSS px (YouTube now
serves its mobile site), and `zoom.defaultPercent` 140.

### 036 — App icons come from Numix Circle; the shell's own glyphs do not (2026-10-16)

The handoff's brand book allows only the built-in stroke set ("only the built-in icon style … no
emoji") and draws apps as lettered tiles. The owner chose Numix Circle for **app** icons, so:

- **App entries** (home favourites, the rail's peek, and the launcher when it lands) show the app's
  own icon from `numix-icon-theme-circle` (GPL-3, packaged, 25.01.31-1). A lettered tile is still the
  fallback when a `.desktop` entry has no icon that resolves, so a missing icon never leaves a blank.
- **The shell's own glyphs** — status bar, toggles, OSD, lock screen — stay the built-in 24-unit
  stroke icons generated from the handoff. The rule in the brand book still holds for everything the
  shell draws about itself; it is only app identity that comes from the icon theme.

Set `LUMEN_ICON_THEME` to override (e.g. `Numix-Circle-Light`, or `hicolor` for the plain set).

**Qt needs its icon search paths set explicitly.** It builds them from `XDG_DATA_DIRS`, and a systemd
service has none, so `QIcon::themeSearchPaths()` is just `(":/icons")` and every lookup returns null
— every icon silently blank. The shell sets them from the XDG defaults at startup. Rendering also
needs `qt6-svg-plugins`: without it Qt has no SVG image format at all and every themed icon fails,
which is not obvious from the error (there isn't one).

### 037 — The shell runs Qt's basic render loop, not the threaded one (2026-10-16)

**Decision.** `lumen-shell` forces `QSG_RENDER_LOOP=basic` from `main()` unless the environment
already sets it.

**Why.** The shell felt sluggish, and the first measurements were misleading: a `FrameAnimation`
frame counter only ticks when the scene renders, so an idle second read as "15 fps" and looked like
jank. With a small item kept rotating to force a repaint every vsync, the real numbers were a locked
**30 fps on a 60 Hz panel, 15 with a panel open** -- exactly half and quarter rate, so frames were
missing the vblank -- while burning **~570% CPU** (nearly six cores).

That cost turned out not to be ours. Hiding the wallpaper, the home screen, the status bar and the
gesture strip one at a time changed nothing: an **empty scene also sat at exactly 30 fps and still
burned six cores**, with Qt reporting `time in renderer: total=0ms`. The cost was entirely in the
present path. Swap interval, legacy vs atomic KMS and an explicit `threaded` loop all stayed at 30;
`QSG_RENDER_LOOP=basic` went straight to **60-63 fps**, and holds 60 with the launcher open, an app
on screen and recents open -- at **0% CPU when idle**, because the basic loop does not spin.

eglfs defaults to the threaded loop, which on this device's llvmpipe/`eglfs_kms` combination costs a
whole vblank per frame. Nothing in the shell's drawing needed optimising; the frames were already
free.

**Consequences.** Animation work should be judged against a forced-repaint measurement
(`LUMEN_FPS_TEST=1`), never against an idle frame counter. The GPU is still llvmpipe, so this is
headroom, not a licence to spend it: the Mali path through libhybris stays the Stage 5a item.

### 038 — Clients are configured in their units, not the shell's (2026-10-16)

**Decision.** `AppLayer` sends `sendMaximized()` a size of `our logical size x
Screen.devicePixelRatio / outputScale`, not its own width and height.

**Why.** Firefox drew 900px wide on a 1080px screen with the wallpaper showing down the side. It was
not ignoring us: we were asking for the wrong thing. The shell's QML runs at `QT_SCALE_FACTOR=2.7`,
so its logical width is 400, while the output advertises an integer scale of **2** to clients and a
client's buffer pixels land 1:1 on the panel. Asking for 400 gets an 800px buffer; Firefox clamped
that to its own 450-unit minimum and drew 900. A client needs `1080 / 2 = 540` of its own units to
cover the screen.

The measurement that settled it: `want 400x825, have 450x825, buffer 900x1650, bufferScale 2,
maximized true` -- the client had accepted maximize and was honouring the size we sent. GTK apps hid
the bug by using the output's width instead of our configure, so they filled the screen anyway.

**Consequences.** One configure at map time is not always enough -- Firefox is still starting then --
so the fit is retried for a few seconds and gives up with a log line rather than looping. If the
shell's scale factor or the output scale changes, this ratio follows them; nothing else needs
touching.

### 039 — GNOME Settings' Displays panel needs Mutter, so it stays shut (2026-10-16)

**Finding, not a defect in the shell.** Tapping *Displays* in GNOME Settings does nothing: no
navigation, no crash, with the shell and the app both still running afterwards. The panel is built
entirely on `org.gnome.Mutter.DisplayConfig`, and on the session bus the shell gives apps that name
"was not provided by any .service files" -- only Mutter provides it, and Lumen is its own compositor.

**Decision.** Do not implement Mutter's display interface. On a phone with one fixed 1080x2400 panel
it would buy resolution and scale controls nobody needs; rotation and night light are hardware work
that is already queued. Display controls live in Lumen's own control panel instead -- brightness is
there now (DECISIONS 037's panel), rotation and night light appear when the sensor and gamma paths
exist.

### 040 — Closing an app puts its window away; the shell never kills it (2026-10-16)

**Decision.** Closing a card asks the app to close and, if the app keeps its window anyway, the
shell stops showing that window. The process is left running. Tapping the app again brings the same
window back.

**Why.** A class of GNOME apps -- Calls, Software -- are background services whose window close is
deliberately a no-op, and the owner pointed out the obvious: **Calls has to stay resident or the
phone stops receiving calls** (Debian ships `org.gnome.Calls-daemon.desktop` for exactly that). An
earlier version of this escalated to SIGTERM and then SIGKILL, which would have meant missed calls.
A phone shell has no business ending a service because its window was dismissed.

Two bugs sat behind the owner's "impossible to close" report, both ours:

- **A card outlived its window.** These apps answer a close by destroying the `xdg_toplevel` while
  keeping the `wl_surface` alive. The shell only dropped a card when the *surface* was destroyed, so
  nothing ever happened. `sweepClosedWindows()` now treats a dead toplevel role as a closed window,
  and runs when a close is asked for and when recents opens.
- **The watchdog could not find the window it had just asked to close.** It matched on the app id
  stored in a QML `var` property, which did not compare equal to the live one (the same trap as
  comparing QObject wrappers handed out by a `ListModel`). Every card now carries a `uid` the shell
  assigns itself, and nothing downstream depends on string or object identity.

**Consequences.** A second open of a slow app is instant, because the window is still there. An app
that is genuinely wedged cannot be killed from the UI yet; if that becomes a problem, it belongs in
a long-press menu on the card, not in the close button.

### 041 — No launcher; the rail is how apps are found (2026-10-17)

**Decision.** The launcher panel is deleted. Home's A-Z rail is the only app list, worked the way
Niagara Launcher's is: a thumb on the rail replaces the favourites, in the same column, with that
letter's apps; sliding up and down changes letter; sliding left onto a row and letting go opens it;
lifting leaves the list up to be tapped. The middle third of the gesture strip is now "home"
(held is still recents).

**Why.** The owner's verdict on the launcher was "honestly useless" -- a full-screen panel with
fuzzy search is a desktop idea, and on a phone it needed the on-screen keyboard to be worth
anything. The rail was already there and already knew every app. Making the two lists one surface
means finding an app is one gesture that never leaves home, and it removes the shell's largest
screen along with its search, tabs and keyboard dependency.

**Consequences.** `Launcher.qml` is gone, and with it milestone 3's Files and Run tabs -- Files had
no backing yet and Run was replaced by a Home button at the owner's request before being deleted
with the rest. Search is gone too; if it is wanted later it belongs on the rail, not in a panel.
The Niagara-style gesture is one `MouseArea` on the rail which keeps its grab and hit-tests the
list through `mapFromItem`, so no second grab is needed while a finger is down.

### 042 — The lock screen is the compositor's own surface, not a client (2026-10-17)

**Decision.** `LockScreen.qml` is drawn by the shell above every other layer. While it is up, home,
apps and the panels are not rendered and no input reaches a client. PAM (`login`) checks the PIN
against the account password. The power key locks and blanks; pressing it again wakes to the lock
screen; the idle timer does the same.

**Why not `ext-session-lock-v1`, which the brief asks for?** That protocol exists so a *separate*
lock client can be trusted by a compositor it does not control -- it guarantees the compositor keeps
the session covered if the locker crashes. Lumen's lock screen is part of the compositor, so there
is no second process to trust and nothing that could draw over it: implementing the protocol would
mean the shell talking to itself. The brief's real requirement -- "do not fake a lock with an
overlay" -- is met by the lock being a state of the compositor rather than a window above apps.

**What is honest about it.** Fingerprint is absent (the reader is behind Android's HAL), so the ring
in the middle opens the PIN pad rather than promising a touch unlock. Torch is dim and dead:
`/sys/class/leds` is empty on this device, the flash is behind the camera HAL. The camera button is
dim for the same reason. Notifications show **counts only** -- who and how many, never a summary or
body -- and cannot be expanded.

**Still missing:** rate limiting. A wrong PIN currently costs nothing, which is recorded in
`docs/SECURITY.md` as a known weakness; it belongs in `Authenticator` rather than QML so it cannot
be skipped by driving the compositor.

### 043 — The modem: what is actually missing (2026-10-17)

**Finding.** Stage 2's exit test assumes calls, SMS and mobile data work. They have never been
tried, and now that they have, the modem does not come up. The pieces that exist:

- The kernel's Samsung modem interface (`cpif`) is loaded and its nodes are there:
  `/dev/umts_boot0`, `umts_ipc0`, `umts_rfs0`, `umts_dm0` and the rest.
- The Exynos RIL binary is on the vendor partition (`/vendor/bin/hw/rild_exynos`, init service
  `ril-daemon`) and **starts** once the Android container is running
  (`setprop ctl.start ril-daemon`).
- ofono and its binder plugin are installed on the Debian side.

What is missing, in the order it blocks:

1. **The modem is never booted.** `/sys/devices/platform/cpif/modem_state` reads `OFFLINE`.
   `/vendor/bin/cbd` (the CP boot daemon) and `/vendor/bin/shared_modem_platform` are both on the
   partition, but **no init service is defined for either** -- the container's init knows 99
   services and none of them boots the modem, even though `init.shared_modem_platform_l.rc` is
   parsed at startup.
2. **No partition is exposed by name.** `/dev/block/by-name` and
   `/dev/block/platform/*/by-name` are empty on the host, so a loader that wants to read modem
   firmware by partition name has nothing to open.
3. **A Samsung HAL the RIL waits for is not installed.** `rild_exynos` loops on
   `vendor.samsung_slsi.telephony.hardware.radioExternal@1.0::IOemSlsiRadioExternal/rilExternal`,
   which hwservicemanager cannot start as a lazy service because nothing provides it.
4. Only then would `android.hardware.radio` appear for ofono's binder plugin to bind to: `lshal`
   currently lists **zero** radio interfaces.

**Decision.** This is a port, not a fix, and it is the real risk in Stage 2 -- a phone that cannot
call is not "a usable phone" whatever else works. It goes on the roadmap as its own piece of work,
starting from (1), since the modem being offline makes everything after it moot. Audio and sensors
are worked first because their failures are better understood and they are needed for a call anyway.

### 044 — Audio and sensors are the same bug: AoC never starts because GSA cannot reach Trusty (2026-10-17)

**Finding.** "The audio HAL returns EINVAL" turned out to be the last link in a chain, and the chain
also explains the sensors. Traced on the device, from the top down:

1. PulseAudio's droid module loads the right HAL (`audio.primary.gs101.so` -- `ro.board.platform`
   resolves to `gs101` through hybris) and then `adev_open` fails with EINVAL.
2. `strace` shows why: the HAL opens `/dev/snd/controlC0..7` and every one is **ENOENT**.
   `/proc/asound/cards` says "no soundcards"; `/dev/snd` holds only `timer`.
3. The ALSA card would be registered by `aoc_alsa_dev`, which **is loaded** -- along with
   `aoc_core`. The card never appears because the AoC itself is not running:

       aoc 19000000.aoc: Loading signed aoc image
       aoc 19000000.aoc: GSA: Failed to start AOC: -5

4. GSA cannot authenticate the image because it cannot talk to the secure side:

       gsa 17c90000.gsa-ns: TZ: failed (-2) to create chan
       gsa 17c90000.gsa-ns: TZ: failed (-2) to connect

5. And that is because **there is no Trusty IPC device**. Trusty itself is alive -- the kernel logs
   `trusty version: Project: slider, Build: 14479685`, negotiates `api version: 5`, registers
   `/dev/trusty-log0` and sets up the tipc virtio vrings on `virtio0` (device id 0x000d) -- but no
   tipc device is ever announced: `/proc/misc` lists only `trusty-log0`, and `/dev/trusty-ipc-dev0`
   does not exist. Every `tipc_create_channel` therefore returns ENOENT.

**Why this matters beyond audio.** The AoC is also the sensor hub on Tensor, so "sensors do not
work" and "audio does not work" are one blocker, not two. `edgetpu abrolhos: GSA failed to retrieve
current status: -5` is the same root as well.

**Ruled out:** module load order (the loader retries until symbols resolve, and `gsa` is loaded in
the end), the HAL library being the stub (`ro.board.platform` resolves and the gs101 HAL loads), the
AoC daemons (`aocd`/`aocxd` run and four audio HALs register in `lshal`), and the container's audio
service holding the device (stopping it changes nothing). Reloading `trusty-ipc` live is impossible:
`gsa`, `aoc_core`, `samsung_dma_heap`, `abrolhos`, `ufs_exynos_gs` and `sjtag_driver` all hold it.

**Then the TEE said it itself.** `/dev/trusty-log0` carries the secure side's own log, and it reads:

    boot args 0x*** 0x*** 0x1000 0x0
    initializing trusty (Project: slider, Build: 14479685, Built: 20:54:31 Nov 21 2025)
    otp-proxy-srv: 155: service is online
    validate_descr:1158: unexpected status 1

So the TEE is alive and brings one service online, and then **rejects the virtio descriptor our
kernel hands it** at `SMC_SC_VIRTIO_START`. Nothing after that can happen: no tipc device is
announced, `GO_ONLINE` is never sent, and the trusty IRQ (GICv3 13, `/proc/interrupts`) reads
**zero on every core** -- the secure side has never once signalled us asynchronously, though
synchronous SMC calls work (that is how the api-5 handshake succeeded).

**What has been ruled out since:**
- *The DTB.* Our boot image is kernel + ramdisk only; the device tree comes from stock
  `vendor_boot`, which we do not touch.
- *Kernel config.* Extracting `.config` from both our kernel image and stock's with
  `extract-ikconfig` gives **zero TRUSTY or VIRTIO differences** (98 unrelated lines differ: PID_NS,
  LTO, MODULE_SIG_PROTECT, TRIM_UNUSED_KSYMS, some netfilter).
- *A missing IRQ driver.* `trusty-irq.o` is compiled into `trusty-core.ko` (its Kbuild), which is
  loaded, and the IRQ is registered.
- *Module load order.* The vendor `modules.load` already has core, log, test, virtio, then ipc.
- *A warm-reboot artifact.* The obvious theory -- that the TEE only lets virtio start once per
  power cycle, so every reboot after the first fails -- was tested with a full cold boot. Same
  error, same missing device, still no sound card. It fails on the very first attempt.

**Next.** `trusty-virtio.c` is in the tree we build from (`private/google-modules/trusty`), so the
cheap next step is rebuilding just that module with the descriptor it passes and the return of
`SMC_SC_VIRTIO_START` logged, and comparing that against what this Trusty build (Nov 2025, newer
than the public LK source, which has no `validate_descr` at all) expects. Only if that comes back
clean is verified-boot gating worth suspecting -- and that would push audio and sensors behind the
custom AVB key and relocking, which is Stage 6 and would change what Stage 2 can promise.

### 045 — Our side of the Trusty handshake is correct; the TEE never answers (2026-10-17)

**Measured, with instrumented modules.** `trusty-virtio.ko` and `trusty-ipc.ko` were rebuilt from
`private/google-modules/trusty` with prints on the SMC returns and on any incoming control message,
shipped inside the ramdisk (`LUMEN_EXTRA_MODULES`, since the initramfs is what loads modules), and
booted with `fastboot boot`. On a full normal boot (304 modules):

    trusty-virtio trusty:virtio: lumen: GET_DESCR id=4294967234 sz=4096 -> 128
    trusty-virtio trusty:virtio: lumen: VIRTIO_START id=4294967234 sz=128 -> 0

    messages from the secure side: 0
    /dev/trusty-ipc-dev0: none
    trusty IRQ fired: 0

So **the TEE accepts our descriptor and our start call**, and then says nothing, ever. Nothing is
wrong with the kernel's half of the handshake.

**Two things this kills.** `validate_descr:1158: unexpected status 1` in the TEE log is **not** the
rejection of our `VIRTIO_START` -- that call returns 0 in the same boot where the message appears,
so the message is at best a later, internal complaint. And deferring `trusty-ipc` (the theory that
a driver binding early dirties the descriptor) does not help: with it deferred, START still returns
0, the IRQ fires once, and no `GO_ONLINE` ever arrives. That configuration also **breaks the boot
outright** -- `gsa` needs tipc symbols and `ufs_exynos_gs` needs `gsa`, so deferring tipc costs the
UFS driver and the phone lands in the initrd's rescue shell with 186 of 304 modules. The deferral is
kept behind `lumen.defer_tipc=1` on the cmdline, off by default.

**What is left.** The TEE brings up exactly one service (`otp-proxy-srv`) where a healthy device
brings up many, and it never announces a tipc device. That is secure-side behaviour we cannot see
into: this Trusty build (Nov 2025) is newer than the public LK source, which has no `validate_descr`
at all. The honest next steps, in order of cost:

1. Find out what a *working* boot looks like, by reading `/dev/trusty-log0` on stock Android. That
   needs stock Android booted, which this phone cannot do safely while userdata holds our rootfs.
2. Check whether the secure side gates on verified boot -- which would mean the custom AVB key and
   relocking (Stage 6) before audio or sensors can work at all.

Until one of those happens, **audio, sensors and anything else behind the AoC are blocked for
reasons outside the kernel**, and that should be said plainly in the roadmap rather than carried as
a to-do that looks fixable.

### 046 — Trusty was blocked by OUR module load order, not by the secure side (2026-10-17)

**The bug.** `trusty-ipc.ko` must be loaded **before** `trusty-virtio.ko`. Our initrd loaded them
the other way round, and that single ordering cost us Trusty IPC, GSA, the AoC, audio and sensors.

**Why the order decides it.** `trusty-virtio`'s probe does two things in one breath
(`trusty-virtio.c`): `trusty_parse_device_descr()` calls `register_virtio_device()` for each vdev,
and then `trusty_virtio_start()` fires `SMC_SC_VIRTIO_START`. The descriptor those share is read by
the TEE, and `trusty_virtio_set_status()` writes the virtio status byte straight into it.
`register_virtio_device()` leaves that byte at `ACKNOWLEDGE` (1) and only goes on to `DRIVER_OK` if
a driver is already registered on the virtio bus, because then `device_add()` probes
**synchronously** inside registration. So:

- tipc loaded first → probe runs inside registration → START sees `DRIVER_OK` → the TEE accepts.
- tipc loaded after → START sees status **1** → the TEE refuses → the vdev never goes online.

**Why stock never hits it.** `modules.load` really does list `trusty-virtio.ko` (288) before
`trusty-ipc.ko` (289) — but Android never loads it in file order. Its modprobe resolves
`modules.dep`, and `gsa.ko` sits at line **127** with deps `trusty-ipc.ko trusty-core.ko`, so tipc
is loaded 161 modules earlier. Our loader walks `modules.load` in order (brute-force passes,
DECISIONS 020), which reproduces the file order and breaks the handshake.

**The fix.** `scripts/make-initrd.sh` preloads `trusty-core.ko` then `trusty-ipc.ko` before the
pass loop.

**Measured, same kernel, only the initrd changed (`fastboot boot`).** Before → after:

| | before | after |
|---|---|---|
| probe vs START | `initializing done` 2.305s, `vring0` 2.315s | `vring0` 3.442088s, `initializing done` 3.443010s |
| `trusty_ipc virtio0: is online` | never | **yes** |
| `/dev/trusty-ipc-dev0` | absent | **present** (502,0) |
| trusty IRQ (GICv3 13) | 0 on all 8 cores | **1** |
| TEE log | `validate_descr:1158: unexpected status 1` | **no such line** |
| GSA TrustZone channel | `TZ: failed (-2) to create chan` | **`TZ: com.android.trusty.gsa.hwmgr.tpu connected`** |
| AoC | `GSA: Failed to start AOC: -5` | attaches: iommu group 4, sram+dram mapped, `sensor power is enabled` |
| ALSA | nothing | `aoc_snd_card_probe` running, retrying `wait for aoc output ctrl` |

**What this overturns.** DECISIONS 045 called `validate_descr: unexpected status 1` a red herring
because `VIRTIO_START` returned 0 in the same boot. Both facts are true and the message was the
smoking gun: the SMC returns success while the TEE rejects that vdev internally. 045 also tested the
*inverse* of the fix — it deferred tipc so it would bind *later*, on the theory that an early bind
dirtied the descriptor. The TEE wants `DRIVER_OK`, not a pristine 0, so deferral could only ever
make it worse. `lumen.defer_tipc=1` is now the wrong direction and should be dropped.

**And it settles the AVB question.** Nothing here is gated on verified boot. Audio and sensors do
**not** need a custom AVB key or a relocked bootloader, so they stay in Stage 2 and the Stage 6
relock experiment is not needed to unblock them.

**Still open.** The AoC is attached but its firmware is still `revision = Offline`, so there is no
sound card yet and the sensor hub is still down (`/sys/bus/iio/devices` holds only the two
`s2mpg1x-odpm` power meters, as before). `aoc_alsa_dev_util: Unknown symbol aoc_online_state` shows
the AoC stack suffers the same load-order disease, which argues for making the initrd loader
dependency-ordered from `modules.dep` rather than brute-forcing passes.

### 047 — The AoC runs and a sound card exists; what still stands between that and audible sound (2026-10-17)

With DECISIONS 046 in place the AoC comes up and `/dev/snd` is populated. Getting there needs one
more step, and audible sound needs more still. Recorded as `scripts/lumen-audio-up.sh`.

**The firmware is never requested.** `aoc_core`'s `aoc_autoload_firmware` module parameter defaults
to **false** and nothing on Lumen sets it, so `start_firmware_load()` is never called from probe.
Writing a name to the driver's `firmware` sysfs attribute calls it directly:

    echo aoc.bin > /sys/devices/platform/19000000.aoc/firmware

This cannot be done from the initrd: `firmware_class.path=/vendor/firmware` and `/vendor` is not
mounted at AoC probe time (10.2s, while the initrd is still loading modules). It belongs in a
post-boot unit. Do **not** use the `force_reload` attribute instead — it reboots the phone.

**The AoC really is healthy afterwards:** `revision` reports `HW Revision : 0x23212`, `services`
lists **69** services with live Tx/Rx counters, `restart_count` and `coredump_count` are 0, and
`com.google.usf` (the sensor hub) is exchanging thousands of messages. `FW Revision : 0x0` appears
to be simply unpopulated, not a failure.

**The speaker is on TDM_RX_0, not I2S_0_RX.** `/vendor/etc/audio_platform_configuration.xml` says
`<cfg id="OUT_SPEAKER_BE_CFG" intf_name="TDM_RX_0" .../>`. Routing EP1 via `I2S_0_RX Mixer EP1`
binds the AoC to `sink:1` and is silent; `TDM_0_RX Mixer EP1` binds to `sink:0` and prepares
`dai TDM_0_RX`.

**Writes must be small.** `aoc_audio_write()` fails outright when
`aoc_ring_bytes_available_to_write() < count`, so a default 15360-byte period dies with EFAULT
(`inconsistent write/read pointers, avail = 0`). `aplay --period-size=480 --buffer-size=1920`
works. `speaker-test` ignores those flags and always fails — use `aplay`.

**Two cs35l41 amps**, `spi13.0` and `spi13.1` (the `R ` controls are the second), are codecs of
card 0, so their controls sit beside the AoC's. Their DSP firmware loads
(`cs35l41-dsp1-spk-prot.wmfw`, 2 algorithms) and they `exit_hibernate` when a stream starts. Two
non-obvious controls: **`Main AMP Enable Switch` is not the same as `AMP Enable` and defaults
off**, and **`PCM Source` defaults to `DSP`**, routing through speaker protection whose
`FIRMWARE_STATE` reads `0x00`; `ASP` bypasses it to the DAC. `AMP PCM Gain` is already at its max
of 20.

**Where it stands: a stream completes but nothing is audible.** With the route bound, both amps
enabled and the DSP bypassed, `aplay` exits 0 and the AoC logs a clean stream start and stop. The
owner heard nothing. Unexplained, and the next thing to chase. Note that
`AoC Speaker Sink Channel Bitmap`, `PCM Playback Switch` and `PCM Playback Volume` start returning
**EPERM** after PulseAudio has touched the card, so check them before concluding anything.

**Why the UI says "no output device".** Two separate reasons:

1. **PulseAudio's droid sink cannot open a stream.** The card loads and `adev_open` now
   *succeeds* (`Opened hw audio device version 3.2`, the EINVAL of DECISIONS 044 is gone), but
   `droid-sink.c: Failed to open output stream.` The module is built for **HAL API 3.1 / Android
   11** against a 3.2 device, and the policy's `primary output` wants `AUDIO_FORMAT_PCM_FLOAT`.
   This is the per-service HAL-client upgrade DECISIONS 018 anticipated. PA also needs
   `config=/vendor/etc/audio_policy_configuration.xml` passed to `module-droid-card`, because it
   only looks in `/odm/etc/` and `/vendor/etc/audio/`, and the file is at `/vendor/etc/`. With it,
   the real mappings parse.
2. **The UI's PulseAudio runs as root.** `lumen-shell` runs as **root** with
   `XDG_RUNTIME_DIR=/run/user/0`, and `droidian` is uid **32011**. A PulseAudio started as
   `droidian` is a different instance that Settings and the volume keys never see. Worth noting on
   its own: the shell being root is a finding for `docs/SECURITY.md`, since the shell is the
   compositor and the lock screen.

**`module-alsa-sink` is not a shortcut, yet.** Loading it on the AoC card fails: PA composes
`plug:hw:0,0` and alsa-lib rejects it ("Unknown PCM plug:hw:0,0"), and its mmap path gets
`SNDRV_PCM_IOCTL_PREPARE failed (-22)`. Retry with `device_id=`, `mmap=0` and small
`fragment_size`.

**Sensors.** Still only `s2mpg1x-odpm` in `/sys/bus/iio/devices`. On Pixel the hub reaches
userspace through the Android **sensors HAL** over the AoC's `acd-*` channels, not iio, so rotation
is now userspace work rather than a kernel wall.

**Addendum, measured during playback (2026-10-17).** Sampled while a 10 s full-scale square wave
was streaming, `aplay` exiting 0:

    cs35l41 spi13.0/spi13.1: main amp event 2      <- POST_PMU, both amps powered UP
    DSP1 Protection 400a4 HALO_HEARTBEAT = 0x8e2a  <- protection DSP alive and ticking
    DSP1 Protection 400a4 HALO_STATE     = 0x02
    DSP1 Protection 400a4 FIRMWARE_STATE = 0x00    <- firmware not configured
    DSP1 Protection cd SPK_OUTPUT_POWER  = 0x00    <- amp reports NO acoustic output
    Speaker Open / Short Status          = 1

So the digital side is complete — AoC consuming, TDM backend prepared, both amps powered and their
DSPs running — and the amp still produces no output power. `FIRMWARE_STATE = 0` with
`SPK_OUTPUT_POWER = 0` is what an unconfigured/uncalibrated speaker-protection firmware looks like;
on Pixel the calibration and the amp's enable sequence are applied by the **audio HAL**, not by
mixer controls. Bypassing the DSP (`PCM Source = ASP`) is silent too.

**Conclusion: stop hand-driving the 476 mixer controls.** The remaining work is to make the audio
HAL do the bring-up, i.e. the per-service HAL-client upgrade of DECISIONS 018 — get
`pulseaudio-modules-droid` built against this device's HAL 3.2 (it is currently API 3.1 /
Android 11) so `droid-sink` can open a stream, or run the vendor audio HAL service in the container
and bridge to it. That also fixes the UI, which reports "no output device" because PulseAudio has
no real sink.

### 048 — Why there is no sound: PulseAudio cannot ask the HAL for PCM_FLOAT (2026-10-17)

**The microphone works.** The owner sees the input level move when they speak. PulseAudio's
`source.primary_input` (module-droid-card) is `RUNNING`. So the AoC, the ALSA card, libhybris, the
Android container and PulseAudio are all sound in the capture direction — the fault is output-only,
and the chain is proven end to end.

**The output profiles this device offers**, from `/vendor/etc/audio_policy_configuration.xml`:

| mixPort | formats |
|---|---|
| primary output | `PCM_FLOAT` only |
| deep buffer | `PCM_FLOAT` only |
| mmap_no_irq_out | `PCM_FLOAT` only |
| raw, hifi_playback | `PCM_32_BIT` |
| voip_rx, incall playback, haptic | `PCM_16_BIT` |

**`pulseaudio-modules-droid-modern` 14.2.103 cannot express float.** Asked for it directly it says
so outright:

    module-droid-card ... format=float32le
    W: droid-util.c: Sample spec format 5 not supported.
    E: droid-sink.c: Failed to open output stream.

PA format 5 is `float32le`. With s16 or s32 PA *can* ask, but it only builds sinks for the
`primary output` and `deep buffer` mappings, which accept nothing but float — so
`open_output_stream()` is refused every time. `adev_open` itself succeeds
(`Opened hw audio device version 3.2`), so this is not the HAL being unreachable; it is one missing
format in the client.

**This single gap explains both symptoms.** No HAL output stream means the HAL never runs its
speaker bring-up, and the cs35l41 amps are configured *by the HAL*, not by mixer controls. That is
why direct ALSA playback also stays silent: `aplay` exits 0, the AoC consumes the stream, both amps
hit POST_PMU and their DSPs tick, yet `SPK_OUTPUT_POWER` stays 0 and `FIRMWARE_STATE` never leaves
0 (the amp DSP also logs `Failed to parse legacy: -19` on its coefficient file, and the second amp's
`R-cs35l41-dsp1-spk-prot.bin` does not exist on the vendor partition).

**Decision: fix the client, not the mixer.** The target is small and specific — teach
`pulseaudio-modules-droid` to map PA's `PA_SAMPLE_FLOAT32LE` to `AUDIO_FORMAT_PCM_FLOAT` in
`droid-util.c`'s format conversion, and build the Droidian package for arm64 in the build container.
Everything else about the module already works, as the microphone proves. Chasing the 476 mixer
controls by hand is the wrong tool and was abandoned.

**Meanwhile the UI gets a real output device.** `lumen-audio-sink.service` starts PulseAudio as
root (`XDG_RUNTIME_DIR=/run/user/0`, matching `lumen-shell`), routes EP1 to TDM_0_RX **after** the
droid card's initialisation — which resets the mixer and unroutes it, so anything loaded from
`default.pa` runs too early and fails `hw_params` — and then loads `module-alsa-sink` on the card.
Settings and the volume keys see a "Speaker" sink instead of "audio unavailable". It will be silent
until the HAL can open a stream, but the plumbing is in place and testable.

### 049 — Lumen has audio: two patches to pulseaudio-modules-droid (2026-10-17)

**The speaker works.** Confirmed on device by the owner ("phone is buzzing"). The fix was in the
HAL client, exactly where DECISIONS 048 pointed, and needed two patches, kept as a rebasable series
in `rootfs/patches/pulseaudio-modules-droid/` against upstream tag **14.2.103**
(`github.com/mer-hybris/pulseaudio-modules-droid`, the version Droidian ships).

**0001 — support `AUDIO_FORMAT_PCM_FLOAT`.** The string `PCM_FLOAT` appeared nowhere in the module.
Two tables needed it: `conversion_table_format` so a PA float sample spec converts to a HAL format
at all, and `string_conversion_table_format` so `format="AUDIO_FORMAT_PCM_FLOAT"` in the vendor
policy XML is recognised while parsing profiles.

**0002 — fall back to a format the port does offer.** With 0001 alone, passing
`format=float32le` opened the sinks but broke the microphone: the 6a's output ports offer
`PCM_FLOAT` only while `primary input` offers `PCM_16_BIT`, so no single `format=` argument suits
both directions. `compatible_port()` already falls back to whatever sample *rate* and *channel
count* a port offers but demanded an exact *format* match, so it now tries the requested format
first and on a second pass accepts one the port advertises. The output path also had to record what
was actually negotiated (`output->sample_spec = sample_spec`, as the input path already did) or the
sink advertises one format to PulseAudio while the HAL plays another.

Result, with no `format=` argument at all:

    sink.primary_output    float32le 2ch 48000Hz   <- "does not offer format s16le, trying float32le"
    sink.deep_buffer       float32le 2ch 48000Hz
    source.primary_input   s16le 2ch 48000Hz       <- microphone still works

**The HAL does the amp bring-up, as predicted.** Once it can open an output stream, the AoC path is
routed by the HAL (`TDM_0_RX Mixer EP1` reads *off* while sound plays) and the cs35l41 DSPs finally
boot: `halo_booted` goes 0 -> 1, which never happened in any hand-driven attempt. Every mixer
control set by hand in DECISIONS 047 was unnecessary; `scripts/lumen-aoc-firmware` no longer touches
them.

**What is installed.** `lumen-aoc.service` requests the AoC firmware (still needed: the
`aoc_autoload_firmware` parameter defaults off). `lumen-pulseaudio.service` runs PulseAudio as root
with `XDG_RUNTIME_DIR=/run/user/0` — the only instance the root-running shell can reach — and its
`ExecStartPost` sets `sink.primary_output` as default. `/etc/pulse/default.pa` passes
`config=/vendor/etc/audio_policy_configuration.xml`, because the module only looks in `/odm/etc/`
and `/vendor/etc/audio/` and the file is at `/vendor/etc/`. Volume control works
(`set-sink-volume 70%` applies -9.29 dB).

**Caveat, since resolved (see 051).** The first build was of **upstream** 14.2.103, which lacks
Droidian's additions — `voice_virtual_stream` had to be dropped from `default.pa` or the module
fails to parse its own arguments. The series is now based on Droidian's fork instead, so that
option is back. Originals are kept at `/var/backups/lumen-padroid-orig/`.

**Still open:** the amps report `SPK_OUTPUT_POWER = 0` and `FIRMWARE_STATE = 0` even while playing
audibly, and the amp DSP logs `Failed to parse legacy: -19` on its coefficient file, with no
`R-cs35l41-dsp1-spk-prot.bin` on the vendor partition for the second amp. Sound works regardless,
so this is now a quality question (speaker protection, calibration, maximum safe volume) rather
than a blocker.

### 050 — The "buzzing" was my own bug, and how to measure audio objectively (2026-10-17)

**Correction to 049.** The speaker did make a noise, so audio was called working. It was not: the
output was a loud distorted buzz whose level ignored the signal entirely. Measured, not guessed --
a file 20 dB quieter came out of the speaker at the same level, and 25% volume sounded identical to
100%.

**Cause, and it was ours.** `stream_config_fill()` converts the PA sample format to a HAL format
*before* calling `compatible_port()`, then overwrites `*sample_spec` with whatever the port settled
on -- but leaves `hal_audio_format` holding the conversion of the *original* request. With patch
0002 substituting float for the requested s16, the HAL was told `AUDIO_FORMAT_PCM_16_BIT` (1) while
PulseAudio fed it `float32le`. The log said so plainly and was misread at first:

    Opened droid output stream ... format: 5 (1)      <- PA format 5 = float32le, HAL format 1 = PCM_16_BIT

Float bytes read as 16-bit integers sit near full scale whatever the amplitude, which is exactly
the measured signature. The HAL's `PCM_FLOAT` support was never broken. Fixed by recomputing
`hal_audio_format` after the format may have changed (folded into patch 0002).

**Verified afterwards, on the default sink:**

| volume | mic rms | 440 Hz (the tone) | 1500 Hz (distortion) |
|---|---|---|---|
| 100% | 1740 | **1119** | 0.44 |
| 25% | 151 | 96.7 | 0.01 |

Clean tone, and 25% is 11.5x quieter -- correct for PulseAudio's cubic volume. Before the fix the
same test gave 440 Hz = 2.98 against 1500 Hz = 15.36.

**How to measure this without ears, which is how all of the above was settled.** The microphone
works, so the phone can record its own speaker:

    parecord --device=source.primary_input --file-format=wav --rate=48000 --channels=1 /tmp/r.wav &
    paplay --device=<sink> /tmp/tone.wav

Then a Goertzel filter over the recording gives the energy at the tone's frequency against a
neighbouring one. A clean tone shows 440 Hz >> 1500 Hz; distortion shows the reverse. Always take a
silence control first: the noise floor here is about rms 12 (-68 dBFS), and streaming digital
silence also gives rms ~15, which is what proves the output is signal-driven rather than a constant
buzz.

**Dead ends, measured and discarded:**
- `flat-volumes = no` -- not the cause of the unresponsive volume; it was left enabled only because
  the default is `yes`, and the one odd reading that suggested it was the owner pressing the volume
  key mid-test.
- The `raw` mix port (PCM_32_BIT) can be enabled by patching `output_enabled()`, which explicitly
  rejects `AUDIO_OUTPUT_FLAG_RAW`, and a sink does appear -- but it is **silent**. Reverted.
- `voip_rx` (PCM_16_BIT, via the `communication` card profile) plays a genuinely clean tone to the
  speaker, which is what first proved the integer path was fine and the float path was not. It is a
  voice path, forced to mono at a fixed rate, so it is not a media sink.

### 051 — The audio patches are based on Droidian's fork, and the package is held (2026-10-17)

`droidian/pulseaudio-modules-droid-modern` branch `droidian` has HEAD **935726a**, which is exactly
what Droidian ships as `14.2.103-1+droidian0+git20240829212213.935726a`. Both patches apply to it
cleanly with `git am --3way`, so the series is now pinned there rather than to upstream
`mer-hybris` 14.2.103, and `voice_virtual_stream=true` is back in `/etc/pulse/default.pa`.

Measured after rebuilding from the fork: 440 Hz energy 1057 against 0.42 at 1500 Hz at full volume,
and 11.4x quieter at 25% — the same as the upstream build, so nothing was lost or gained in sound
quality by the rebase; what it buys is parity with the distribution.

`pulseaudio-modules-droid-modern` is now **`apt-mark hold`**-ed. Without that, a routine
`apt upgrade` would replace our six `.so` files with Droidian's unpatched ones and the phone would
go silent again with no obvious cause. `rootfs/patches/pulseaudio-modules-droid/README.md` records
the pinned base, the build recipe, the six files to install, and the microphone-loopback method for
checking the result.

### 052 — Sensors are blocked by the same kind of gap as audio: sensorfw speaks HIDL, the device is AIDL (2026-10-17)

With the AoC running (046, 047) its sensor hub is alive — `com.google.usf` shows thousands of
messages in `/sys/devices/platform/19000000.aoc/services` — and the Android sensors HAL runs inside
the container (`/vendor/bin/hw/android.hardware.sensors-service.multihal`,
`init.svc.vendor.sensors-hal-multihal: running`). Everything needed on the Debian side is already
installed: `sensorfwd` with its hybris plugins, and `hadess-sensorfw-proxy`, which serves the
`net.hadess.SensorProxy` name that the shell's rotation control probes for.

**It still does not work, and the reason is a HAL-client version gap.** `sensorfwd` starts, loads
every plugin, and then repeats:

    Could not find remote object for sensor service. Trying to reconnect

`libhybrissensorfw-qt6.so` (via libgbinder) looks only for the **HIDL** HAL:

    android.hardware.sensors@1.0::ISensors/default
    android.hardware.sensors@2.0::ISensors/default
    android.hardware.sensors@2.1::ISensors/default

This device publishes sensors only as **AIDL**: `service list` shows
`android.hardware.sensors.ISensors/default`, and `lshal` lists no HIDL `ISensors` at all (only
`android.frameworks.sensorservice@1.0::ISensorManager`, which is the framework's manager, not the
HAL). Android 16 dropped the HIDL sensors interface, so there is nothing for sensorfw to bind to.

Downstream, `hadess-sensorfw-proxy` fails to create every backend ("Could not create sensorfw
backend") and then segfaults, so `net.hadess.SensorProxy` never appears and the shell correctly
shows rotation as unavailable.

**Decision: upgrade sensorfw rather than write anything.** Upstream `sailfishos/sensorfw` already
carries `core/hybrisbackend_binder_aidl.cpp`; Droidian ships 0.14.8
(`+git20250414130959.feafda8`), whose library references only the HIDL names. So this is the same
shape of fix as the audio one (DECISIONS 048-051) — build a HAL client that matches the device's
HAL generation — and it is a package build, not new code. It is a bigger build than the PulseAudio
module (Qt, several packages), so it is left for a dedicated session.

`iio-sensor-proxy.service` is **disabled** again: Droidian's drop-in replaces its ExecStart with
`hadess-sensorfw-proxy`, which core-dumps without a working sensorfw backend, and there is no point
having it fail on every boot. Re-enable it together with the newer sensorfw.

### 053 — Bluetooth works: a vhci module, and a bluebinder that speaks AIDL (2026-10-17)

`hci0` is up and scanning: `bluetoothctl scan le` finds real devices with RSSI, on the phone's own
address `AC:3E:B1:16:B5:DC`. Four separate things were in the way.

**1. No virtual HCI transport.** The GKI has `CONFIG_BT=m` but `CONFIG_BT_HCIVHCI` unset, so
`/sys/class/bluetooth` was empty and there was nothing for a userspace bridge to write into.
`kernel/lumen_defconfig` now sets `CONFIG_BT_HCIVHCI=m`. It must be `=m`, not `=y`: it depends on
`BT`, and forcing `CONFIG_BT=y` would drop `bluetooth.ko` from the module set that the phone's own
`btqca`/`hci_uart`/`btsdio`/`rfcomm` modules load against. The fragment's header said new `=m`
modules fail the build because Kleaf's GKI module list is curated — true, so
`scripts/kernel-build.sh` gained a `MODULE_NOW` array that *adds* the `.ko` to `aosp/modules.bzl`,
the mirror image of the existing `BUILTIN_NOW` that removes entries, and keeps the built module.

**No flash was needed.** `hci_vhci.ko` from today's build loads straight into the running kernel
(same vermagic, `MODULE_SIG_FORCE` off, `TRIM_UNUSED_KSYMS` off), taking `bluetooth`'s user count
from 14 to 15 and creating `/dev/vhci`. The rebuilt `boot.img` is in
`~/lumen-work/out/lumen_defconfig/` if the config is ever wanted in the kernel proper.

**2. Droidian's bluebinder is HIDL-only; this device is AIDL-only.** `bluebinder` 1.0.17 looks for
`android.hardware.bluetooth@1.0::IBluetoothHci/default`. `lshal` lists **no** HIDL bluetooth
interface at all; `service list` has AIDL `android.hardware.bluetooth.IBluetoothHci/default`. Same
gap as sensors (052). Upstream `mer-hybris/bluebinder` HEAD has an AIDL path (PR #40), so it is a
build, not a port — but it needs `GBINDER_STABILITY_VINTF`, which Droidian's libgbinder 1.1.33 does
not have at all (no stability symbols, nothing in its headers). libgbinder 1.1.54 in turn needs a
newer libglibutil (`gutil_cleanup.h`).

Built libglibutil 1.0.83, libgbinder 1.1.54 (`make release LIBGLIBUTIL_PATH=...`) and bluebinder
into **`/opt/lumen-bt`**, deliberately *not* over the system libraries: ofono's binder plugin and
sensorfw link against the system libgbinder, and replacing it to fix Bluetooth would risk them for
no reason. `LD_LIBRARY_PATH=/opt/lumen-bt/lib` in the unit keeps the new one private.

**3. libgbinder was told the wrong Android version.** Droidian ships
`/etc/gbinder.d/13-android-t.conf` with `ApiLevel=33`; this vendor image is Android 16. libgbinder
picks its servicemanager protocol from that number, so every AIDL lookup failed with "Failed to
connect to bluetooth binder service" until `99-lumen-android-16.conf` set `ApiLevel=36`. libgbinder
1.1.54 understands up to `aidl6`. Nothing working today uses gbinder — ofono's and sensorfw's
plugins are both non-functional — so raising it system-wide costs nothing and is simply correct.

**4. The systemd unit predates AIDL, three ways.** Droidian's `bluebinder.service` runs
`DevicePolicy=strict` allowing `/dev/hwbinder` but **not `/dev/binder`**, where the AIDL service
lives ("Can't open /dev/binder: Operation not permitted"). Its
`ExecStartPre=/usr/bin/waitforservice` core-dumps here (`linker_tls unregister_tls_module` CHECK
failure under libhybris) and fails the unit even though the service it waited for is running. And
its `ExecStartPost=bluebinder_post.sh` hangs, because the script's `getprop` cannot run under that
device policy — leaving the unit "activating" forever while `hci0` was in fact already up. The
drop-in clears both and allows `/dev/binder`.

**Started with the radios, not at boot.** The Bluetooth HAL is an Android service inside the
container, and the container must not start at boot (DECISIONS 025; `scripts/lumen-android.service`
reboot-looped the phone when tried). So `bluebinder.service` is `PartOf=`/`After=`
`lumen-android.service` and pulled in by it: Bluetooth arrives when "Start radios" is tapped.

**Shell.** `m_bluetoothAvailable` was computed once in `probe()` at startup, so the toggle could
never notice an adapter that appears minutes later. Moved into `refresh()`, next to the volume
probe. Installed by `scripts/install-bluetooth.sh`.

### 054 — The modem: one blocker dissolved, the real one named (2026-10-17)

Re-examined with the container and Trusty working. `modem_state` still reads `OFFLINE`.

**Dissolved: "no partition is exposed by name" (043 blocker 2).** `/dev/block/by-name` indeed does
not exist, but **`/dev/disk/by-partlabel/` does**, courtesy of Debian's udev:
`modem_a -> ../../sda12`, `modem_b -> ../../sda20`, plus `modem_userdata`. Whatever boots the CP can
be pointed at the firmware, or the `by-name` links can simply be created from the partlabels for the
active slot.

**The real blocker, now precise: nothing on the device boots the CP, and stock does not either.**
`/vendor/bin/cbd` (the CP boot daemon) and `/vendor/bin/shared_modem_platform` are both present and
executable, but **no init service anywhere defines them**. Searched `/vendor/etc/init/`, and — by
mounting the stock images read-only from their device-mapper nodes (`dynpart-system_a`,
`dynpart-system_ext_a`, `product_a`) — stock's own `/system/etc/init/`, `system_ext`, `product` and
the activated `/apex/*/etc/`. Nothing matches `cpboot`, `/vendor/bin/cbd` or
`shared_modem_platform`. `/vendor/etc/init/hw/init.gs101.rc` mentions `cbd` only to create its log
directory, and `/vendor/etc/init/init.shared_modem_platform_l.rc` is **0 bytes**. The only radio
service defined anywhere is `ril-daemon` (`/vendor/bin/hw/rild_exynos`).

So on this build the CP is started by something outside the images we have — most likely the
bootloader or a component of the Android framework we do not run. Running `cbd` by hand printed only
the libhybris linker warning and no usage text, so its arguments still have to be recovered (from
the binary's strings, or from another Tensor device's init).

**Plus the HAL gap, as everywhere else:** `rild_exynos` waits for
`vendor.samsung_slsi.telephony.hardware.radioExternal` which nothing provides, and the radio
interfaces that do exist are AIDL, while ofono's binder plugin is the HIDL-era one.

**Decision: the modem stays its own project and is not Stage 2 work.** It needs the CP boot
sequence recovered, the `by-name` links, and an AIDL radio client — three independent pieces, the
first of which is not documented anywhere in the images on the phone. Audio, Bluetooth and sensors
were all one-component fixes; this is not.

### 055 — The modem boots: modem_state is ONLINE (2026-10-17)

`/sys/devices/platform/cpif/modem_state` reads **ONLINE**, stably, and `rfsd` is serving the CP.
DECISIONS 043's first and hardest blocker — "the modem is never booted" — is solved.
`scripts/lumen-modem-up.sh` does it.

**The invocation, and how it was found.** No init service for `cbd` exists anywhere on this device
(DECISIONS 054 checked /vendor, stock system/system_ext/product and the apexes), so it was
reconstructed from three sources: `cbd`'s own getopt string (`hdt:s:b:m:n:o:p:P:B:D:`, with a usage
block that documents only some of it), the `init.baseband.rc` of Exynos 990 devices carrying the
same modem family, and LineageOS's `cpboot_v3` source for the parts the binary does not explain.

    cbd -t s5100sit -P by-name/modem -bs -me -B umts_boot0 -D umts_dm0

**The one thing that mattered most: `-t s5100sit`, not `s5100`.** Both are accepted. Plain `s5100`
selects a path that wants `/mnt/vendor/efs/nv_5g_data.bin` for the normal NV and leaves the
*protected* NV path null, so it always died at

    NV(/mnt/vendor/efs/nv_5g_data.bin) opened (fd 8)
    ERR! NV((null)) open fail (Bad address)
    ERR! prepare_boot_args fail / start boot fail

`s5100sit` is the SIT variant: `max_stage` 8 rather than 7, and the `nv_normal.bin` +
`nv_protected.bin` pair this phone actually has. In LineageOS's source those two paths are
compile-time defaults inside `#ifdef CONFIG_PROTOCOL_SIT`, which is why no command-line option sets
them. `-t s5300` is rejected ("Unknown modem") even though the binary prints "S5300 SPI boot
device" from the CDT, and `-s` is not a protected-NV option at all but "SRINFO type" (it exits 234).

Other pieces: `-P` takes a path under `/dev/block`, and Droidian has no `/dev/block/by-name` — but
udev does provide `/dev/disk/by-partlabel`, so the script builds the links from it for the active
slot. The firmware is not read from the `modem` partition directly; cbd picks
`/mnt/vendor/modem_img/images/default/modem.bin` and loads 8 stages: TOC, BOOT, MAIN, VSS, APM,
NV_NORM, NV_PROT. It reads the board id from `ro.boot.cdt_hwid` (platform 2, product 5, board 6,
rf_sku 3); the omarchy-mobile Tensor G2 port reports the main firmware hangs after INIT_END without
it, so its presence here matters.

**rfsd is required too.** Until it runs the kernel repeats
`umts_rfs0 ... rx_demux fail (err -19)` and `oem_ipc1 is not opened` — the CP is alive and pushing
remote-filesystem and OEM IPC traffic that nothing is listening for. `/vendor/bin/rfsd` needs no
arguments; it logs `ModemStateMonitor::OnModemBootDone] Modem is ONLINE`, opens `umts_rfs0`, and the
errors stop.

**NV safety.** EFS is remounted **read-only** before cbd runs, and the boot succeeds that way, so
nothing writes the radio calibration. This matters: an earlier attempt with no `-t` at all found
`nv_5g_data.bin` missing and **created** it (524288 bytes) in the live EFS. `nv_normal.bin` and
`nv_protected.bin` were verified unchanged by md5 afterwards, and the stray file was removed. Fresh
images of `efs`, `efs_backup` and `modem_userdata` plus a tar of the live EFS files were taken to
`~/lumen-backups/pre-modem-20261017/` first. CLAUDE.md rule 3 stands: the modem stack never writes
those partitions, which is also the rule the omarchy-mobile port adopted.

**What is still missing for calls, SMS and data: a client that speaks SIT.** The CP is up and
serving, but nothing talks to it. `rild_exynos` starts and exits 0 because
`vendor.samsung_slsi.telephony.hardware.radioExternal@1.0::IOemSlsiRadioExternal/rilExternal` is
not on this device at all (hwservicemanager: "Tried to start ... as a lazy service, but was unable
to"), and it is proprietary, so that route is closed. ofono's binder plugin wants a HIDL radio HAL,
and this image has only AIDL — the same gap as Bluetooth (053) and sensors (052).

The precedent to follow is **omarchy-mobile** (MIT, `derekross/omarchy-mobile`), which has the same
modem family ONLINE on cheetah/gs201 and, as of 2026-10-13, answering SIT requests with its own
`omamobile-modem` userspace. Its `device/cheetah/MODEM-PLAN.md` is the best available map, including
warnings we should respect: never touch the modem's PCIe BARs from userspace while CPIF may have the
link down (it hung their SoC), and every modem power-off costs one recovered UFS error-handler pass.

**So the modem is now one component away rather than three.** The CP boot sequence and the by-name
problem are both solved; what remains is a SIT client, and one exists to port rather than invent.

### 056 — The RIL starts, and stops on a missing audio-extension service (2026-10-17)

With the CP online (055), the next link is the RIL. It now runs real vendor code, and stops at a
precise, named place.

**`rild_exynos` needs `-l <ril impl library>`, and the right one is `libsitril.so`.** Its usage
string is `Usage: %s -l <ril impl library> [-- <args for impl library>]`, and the vendor's own
service definition (`/vendor/etc/init/rild_exynos.rc`) passes **no** `-l` at all — which is why
`ctl.start ril-daemon` produced a process that exited instantly. Starting it by hand with
`-l libril_sitril.so` (the obvious guess, and the only `*ril*` library rild itself links) fails too:

    RIL_Init not defined or exported in /vendor/lib64/libril_sitril.so

That message is invisible in logcat; it was recovered by stracing rild's writes to `/dev/socket/logdw`.
Of the vendor's RIL libraries, only two export `RIL_Init`: `libreference-ril.so` (the AOSP stub) and
**`/vendor/lib64/libsitril.so`**, which is this device's real Samsung IPC Telephony RIL.

**With that, the RIL genuinely initialises:**

    rild_exynos: RilAudioClientImpl NotifyNetworkInfoToAudioService()
    rild_exynos: RilAudioClientImpl CheckAudioService() Start to check HIDL audio ext.
    rild_exynos: RilAudioClientImpl NotifyNetworkInfoToAudioService() sending rat: 0, band: 0, inCsCall: 0, inImsCall: 0

**And then it dies, about five seconds in, every time, on that audio check.** The service it waits
for is Google's Whitechapel audio extension — `vendor.google.whitechapel.audio.audioext@4.0.so`
(HIDL) and `vendor.google.whitechapel.audio.extension-V7-ndk.so` (AIDL) are both linked by
`libsitril.so`. On stock that interface is served by the Android **audio HAL service**
(`android.hardware.audio@7.1::IDevicesFactory/default`, declared in
`/vendor/etc/vintf/manifest.xml`). Lumen does not run it: PulseAudio loads the audio HAL
**in-process** through libhybris, which is precisely why audio works at all (048-051). So the two
things collide — the design that gave us sound is the reason the RIL cannot finish starting.

Running it as uid `radio` with the rc's groups behaves identically, `/dev/socket/rild` is never
created, and nothing ever opens `/dev/umts_ipc0`, so the RIL dies before its IPC comes up.

**One correction to DECISIONS 043.** The `vendor.samsung_slsi...radioExternal` lazy-HAL failures
that 043 read as rild's blocker are not rild's at all: the processes waiting for it are
`/vendor/bin/bipchmgr` and `/vendor/bin/hw/gpsd` (assisted GPS). rild never asks for it. Also, all
eleven HIDL `android.hardware.radio@1.x` / `radio.config` / `radio.deprecated` libraries **are**
present in `/vendor/lib64`; the ENOENTs for them under `/android/system/lib64` and `/odm/lib64` in
an strace are just the linker walking its namespace list.

**Next step, and it is bounded.** Give rild something that answers the audio extension. It only
pushes network state at it (`NotifyNetworkInfoToAudioService` with rat/band/inCsCall/inImsCall), so
a small gbinder-based stub registering that interface is the cheap experiment, and we now have a
newer libgbinder built for exactly this kind of job (053). The alternative — running the real
`android.hardware.audio@7.1` service in the container — would contend with PulseAudio for the same
HAL and risks the working audio, so it is the fallback, not the first try.

After that the chain is: rild up → it registers radio interfaces → ofono binds them. ofono's binder
plugin is HIDL-era while this image is AIDL (052, 053), so expect that gap next, with
`libgbinder-radio` 1.5.4 already installed as the likely place to look.

### 057 — The RIL attaches to the modem; the last gap is HIDL vs AIDL radio (2026-10-17)

Following 056, `rild_exynos` now runs and **opens the modem's IPC channels** — `cpif: ipc_open:
umts_ipc0` and `umts_ipc1 by rild_exynos` — so the RIL is attached to the CP over SIT. Three
corrections and one real blocker got us there.

**The audio-extension theory in 056 was wrong.** `vendor.google.whitechapel.audio.audioext@4.0::IAudioExt/default`
**is** registered, and the process serving it is **our PulseAudio** (`lshal` points at its pid):
PA loads the audio HAL in-process through libhybris, and the HAL registers its own extension. So
nothing was missing there, and the gbinder stub written for it was deleted unused. Two things were
learned on the way and are worth keeping: Android's `servicemanager` would not accept a stub
registration of the AIDL `vendor.google.whitechapel.audio.extension.IAudioExtension/default`
(gbinder reported success, `service check` still said "not found" — most likely because the name is
not declared in a VINTF manifest), and the HIDL interface *is* declared in
`/vendor/etc/vintf/manifest.xml`, which is why the HAL's own registration works.

**The real blocker was `libicuuc.so`.** strace put it beyond doubt — rild's last act before
`exit_group(1)`:

    openat("/android/system/lib64/libicuuc.so") = ENOENT
    openat("/odm/lib64/libicuuc.so")            = ENOENT
    openat("/android/vendor/lib64/libicuuc.so") = ENOENT
    exit_group(1)

ICU is in the i18n apex (`/apex/com.android.i18n/lib64/libicuuc.so`), which bionic cannot find
because **`/linkerconfig/ld.config.txt` does not exist** — the warning every hybris client has been
printing all along. `LD_LIBRARY_PATH` does not help: bionic uses namespace configuration, not that
variable.

**Generating the linker config makes rild live.** `/apex/com.android.runtime/bin/linkerconfig
--target /linkerconfig` produces a 1189-line `ld.config.txt`, and with it rild survives
indefinitely instead of exiting in five seconds, and attaches to `umts_ipc0`/`umts_ipc1`.

**But that config does not fit our mount layout, so it is left off.** Our Android tree is bind-mounted
under `/android/`, while the generated namespaces mix prefixed and unprefixed paths, so
`/system/bin/service` and `lshal` stop linking at all:

    CANNOT LINK EXECUTABLE "/system/bin/service": library "libc.so" ... not accessible
    for the namespace "(default)" ... permitted_paths=".../apex/com.android.runtime/lib64/bionic"

Rewriting `/apex/` to `/android/apex/` in the file fixes some of it but not the `permitted_paths`
of every namespace. **PulseAudio was restarted with the patched config and came back with its sinks
intact**, so audio is not at risk either way, but losing `service`/`lshal` costs us the tools used
to diagnose all of this. `/linkerconfig` is a tmpfs, so it never survives a reboot; it is currently
**unmounted**, and generating it is a per-session step whenever the RIL is wanted. Teaching
`lumen-android-prepare` to generate a *correct* config for the `/android/` layout is the proper fix
and would remove the linker warning from every hybris client at once.

**Also corrected from 056:** `vendor.rild.libpath` was already `libsitril.so`, so rild loads the
right RIL on its own and needs no `-l`; the "RIL_Init not defined or exported" error came from
guessing `libril_sitril.so`. Unrelated, and noticed while reading logs:
`/vendor/bin/hw/android.hardware.usb.gadget-service.gs101` SIGABRTs every five seconds in a restart
loop of its own.

**The last gap, and it is the same one as sensors and Bluetooth.** With the CP online and the RIL
attached, ofono still cannot bind:

    binder-wait: Waiting for android.hardware.radio@1.0::IRadio/slot1

ofono's binder plugin waits for the **HIDL** radio interface; rild on this Android 16 vendor image
publishes **AIDL**. Droidian ships `ofono-binder-plugin` 1.1.15 and `libgbinder-radio` 1.5.4, both
HIDL-era, while upstream `mer-hybris` has AIDL support in both (26 and 11 code references
respectively). So this is a **build**, exactly like bluebinder (053), against the libgbinder 1.1.54
already built on the phone — not a port, and not new code.

**Next session, in order:** build upstream `libgbinder-radio` and `ofono-binder-plugin`; generate a
layout-correct linker config in `lumen-android-prepare`; then ofono should bind the radio and a SIM
can finally be tested. There is still no SIM in the phone, which is needed for registration, calls,
SMS or data.

### 059 — Lumen makes and receives phone calls (2026-10-17)

**Tested on the owner's own SIM, and it worked.** Incoming and outgoing calls both connect, and the
audio was reported "flawless" in both directions — their voice reached the other party and the
other party came out of the speaker. In-call audio needed **nothing extra**: the RIL routes it
through the same AoC path PulseAudio set up (048-051), so the Whitechapel audio-extension worry of
056 never materialised.

**The chain, all of it:**

    cbd -t s5100sit        CP boots, modem_state ONLINE          (055)
    rfsd                   serves the CP's remote filesystem     (055)
    linkerconfig           generated, or rild cannot find libicuuc.so  (057)
    rild_exynos            attaches to umts_ipc0/umts_ipc1       (057)
    ofono + our plugins    AIDL radio, /ril_0 with the real IMEI (058)
    gnome-calls --daemon   the telephony UI                      (this entry)

**Registration, measured:** `Status: registered`, `Technology: lte`, `Name: 48`, MCC 272 / MNC 05,
`CellId` changing as it handed over between cells, `Strength` 1-9% (case off, indoors). SIM read
fully: ICCID, IMSI, operator, `PinRequired: none`. `ConnectionManager` reported `Attached: true`.
An incoming call arrived as `CallAdded ... State: 'incoming'` with the caller's number, went
`active` when answered, and an outbound call went `dialing -> alerting`.

**Two things the owner found, which matter more than the happy path:**

1. **Every call leaves a dead card in Recents.** Each call creates a new gnome-calls toplevel, and
   when the call ends the card stays and cannot be swiped away. The shell appends to
   `openAppsModel` in `XdgShell.onToplevelCreated` and only removes on the delegate's
   `onSurfaceDestroyed` (`AppLayer.qml`), but GTK does not destroy the xdg_surface when a call
   window closes — it unmaps and keeps it, which is also what DECISIONS 040 relies on for ordinary
   apps ("closing an app puts its window away; the shell never kills it"). For a dialler that opens
   a window per call, that policy accumulates junk. **Fix to try:** treat an unmapped toplevel as
   closed for Recents purposes (drop entries whose surface has no buffer), or key the model on
   appId so a second window of the same app replaces the first. Needs testing with a SIM in.

2. **The stack does not survive a CP reboot.** After `cbd` re-boots the modem, ofono logs
   `Querying PIN authentication state failed` and the SIM only reads as far as its ICCID: no IMSI,
   no `NetworkRegistration`/`MessageManager`/`ConnectionManager`, and the dialler's buttons grey
   out. The only recovery found was **physically re-seating the SIM** with the stack running, which
   drives a full SIM init. So the bring-up order matters and should be done once: rfsd, then cbd,
   then rild, then ofono. This is the most important thing to fix before telephony is dependable.

**What does not work yet.** Mobile data: `ConnectionContext.SetProperty Active` returns
`org.ofono.Error.NotImplemented`, so the binder plugin's GPRS-context path is not wired for this
setup. Also, nothing in the shell shows cellular state — no signal strength, operator or data
toggle — because the status bar and control panel predate the modem. ofono now exposes all of it
(`NetworkRegistration.Strength`/`Name`, `ConnectionManager.Powered`), so this is ordinary shell work.

**Persistence, as far as it can go.** `lumen-modem.service` runs the bring-up and is pulled in by
`lumen-android.service`, so tapping "Start radios" now boots the modem and starts telephony. It
cannot be done at boot: the container still must not start there (DECISIONS 025). The shell starts
`gnome-calls --daemon` and `gsd-rfkill` itself, through its own `Launcher` — a bare environment
makes gnome-calls abort with "the server doesn't advertise the android_wlegl global!", because
without `LIBGL_ALWAYS_SOFTWARE`/`GALLIUM_DRIVER`/`GSK_RENDERER=cairo` GTK takes the hybris EGL path
instead of shm (DECISIONS 030).

**EFS was never written.** The RAM-copy experiment (a tmpfs over `/mnt/vendor/efs`) made things
*worse* — the SIM read back only partially — and was reverted; `nv_normal.bin` and
`nv_protected.bin` md5s were verified identical to the originals afterwards. The real partition
stays read-only during CP boot, and that is sufficient. Backups from before any of this:
`~/lumen-backups/pre-modem-20261017/`.

### 060 — Telephony is no longer one-shot, Recents keeps one card per app, and the shell shows cellular (2026-10-17)

Three fixes for what the owner hit while using the phone as a phone.

**1. The bring-up is idempotent, which is the real fix for "one-shot" telephony.** DECISIONS 059's
worst bug was that re-running the modem bring-up re-booted a live CP, after which ofono failed with
"Querying PIN authentication state failed", the SIM read only as far as its ICCID, and the dialler
greyed out — recoverable only by physically re-seating the SIM. `scripts/lumen-modem-up.sh` now
skips `cbd` when `modem_state` is already `ONLINE` ("CP already ONLINE, leaving it alone") and skips
restarting ofono when `/ril_0` already answers. Verified: running it against a working stack prints
both messages and disturbs nothing. It also now starts **rfsd before** booting the CP, because the
CP fetches NV and calibration from the AP during its own init, and sets `TechnologyPreference` to
`any` so registration can fall back off LTE.

That does not make the stack survive a *deliberate* CP reboot — nothing here fixes the underlying
SIM-init failure — but it removes the way the owner actually triggered it, which was simply running
the bring-up twice.

**2. One card per app in Recents.** A dialler opens a fresh `xdg_toplevel` for every call and
answers a close by keeping its window (DECISIONS 040 — Calls must stay resident or the phone stops
receiving calls), so appending each one left a dead card per call that could not be swiped away.
`Main.qml` now calls `dropOtherWindowsOf(uid, appId)` when a window appears and again when GTK sets
`app_id` a moment later: an app's older window stops being listed. The process and the surface are
left alone, exactly as `closeApp` does — this only decides what Recents shows. Untested against
real calls; the SIM is out of the phone.

**3. The shell shows cellular state.** `controls.h` gained `cellAvailable`, `cellStatus`,
`cellOperator`, `cellTech`, `cellStrength`, `mobileData` and `mobileDataAvailable`, probed in
`refresh()` (not `probe()`, because ofono only exists once the radios are started) by reading
`NetworkRegistration.GetProperties` and `ConnectionManager.GetProperties` through `gdbus` and
picking the fields out of the GVariant. The status bar shows the operator and bearer — "48 LTE" —
when Wi-Fi is not the active network, or "No service" when a modem is present but unregistered. The
control panel gained a **Mobile data** tile wired to `ConnectionManager.Powered`, reading "No modem"
when ofono is absent. It deliberately does not pretend to carry data: activating a context still
returns `NotImplemented` (059), so the tile reports the radio's data side and nothing more.

**The signal glyph is ours.** The design system ships 23 icons and none means "cellular"; borrowing
`wifi` would have been a lie. Rather than hand-editing the generated `Icons.qml`, `gen-icons.py`
gained a `LUMEN_EXTRA` map — four ascending bars, 24-unit grid, 2px round strokes, no fill — so
regenerating from the bundle keeps it and it stays obvious which shapes are ours. The owner approved
drawing one. Keep that list short: a sprawl of hand-drawn icons defeats the point of a brand book.

**Still open after this:** mobile data (`NotImplemented`), the SIM-init failure after a CP reboot,
sensors/rotation (052), and the Recents and cellular UI work both want a SIM in the phone to
confirm.

**Addendum (same day): cellular gets its own slot, and a hotspot tile.**

The first cut had Wi-Fi win the status bar's single network slot and fall back to cellular. The
owner then looked for the signal while on Wi-Fi and saw nothing — correctly, but uselessly. A phone
shows both, so `StatusBar.qml` gained a `cell` property with its own `signal` glyph beside the
Wi-Fi pair; the SSID stays the thing that elides when the pill runs out of room next to the
hole-punch camera.

A **Hotspot** tile joins it, driving NetworkManager's shared-AP mode
(`nmcli device wifi hotspot ssid Lumen password lumen-hotspot`, down via the `Hotspot` profile) and
detected by looking for an active `802-11-wireless` connection named `Hotspot` rather than trusting
a name. Two honest limits are in the UI rather than hidden: one radio cannot be client and access
point at once, so turning it on drops the current Wi-Fi network, and it shares whatever the default
route is — which means no internet for guests until mobile data works, hence the subtitle reads
"Off, no data" when `ConnectionManager.Powered` is false. Password is fixed (`lumen-hotspot`) and
should become generated-and-shown when there is a Wi-Fi panel worth the name.

Verified with the owner's SIM in: `registered`, `lte`, `48`, `Attached: true`, `Powered: true`, no
QML errors. Signal strength swings between 0x01 and 0x19 indoors with the case off.

### 061 — The bar that fits, a wallpaper that sticks, a theme you can pick, and double tap (2026-10-17)

A day of daily-driving turned up five things, none of them deep: the status bar had outgrown its
pill, the wallpaper never changed, the three themes had no UI at all, the screen could only be
turned off with the power key, and cellular kept vanishing from the bar.

**The bar: the battery moves to the clock.** The 6a's hole-punch camera splits the bar in two, and
each pill gets half the screen minus the gutter. Cellular (glyph, operator, bearer, strength),
Wi-Fi (glyph, strength) and battery (glyph, percent) do not fit in one of those halves — measured
at about 250 units of content for 158 of room — and what fell off the right-hand edge was the
battery. So the battery now sits beside the clock, which had the whole left pill to itself, and the
right pill holds the two radios. The camera band was also narrower than we had allowed: the hole is
about 4.7mm, 26 units, where `punchWidth` reserved 64; it is 44 now, which is still generous and
gives each pill 12 more units. The operator name is the one part that elides, the way the SSID used
to be. The SSID itself is gone from the bar — it is in the control panel's Wi-Fi tile, where there
is room — and ofono's bearer is shown the way a phone says it: `lte` → **4G**, `nr` → 5G, `umts` →
3G, `gsm`/`edge` → 2G.

**Cellular was never actually displayed.** The bindings read `sysStatus.cellOperator` and friends,
but those properties live on `Controls`, not `SysStatus` — so the whole expression was `undefined`
and the slot silently rendered empty. It is bound to `controls` now. Two related fixes: the
cellular probe got its own 8-second timer (`refreshCellular`), because the status bar shows it
whether the panel is open or not and the panel's own poll is 30 seconds while closed; and a single
unanswered `gdbus` call no longer blanks the slot — ofono goes quiet while it is busy, and three
misses in a row are now required before the shell admits there is no modem. Signal strength is the
mean of the last three readings: ofono reported 25, 25, 9 and 1 in four samples from a phone lying
still on a desk, and a bar that flickers like that reads as broken.

**The wallpaper: apps write a keyfile, and the shell was reading dconf.** Apps run with
`GSETTINGS_BACKEND=keyfile` and their own `XDG_CONFIG_HOME` (launcher.h), so when Settings'
Appearance panel sets `org.gnome.desktop.background picture-uri` it lands in a plain ini file, not
in root's dconf — which is why `gsettings get` as root kept returning the stock Adwaita picture and
the home screen never changed. Worse, that config directory was `/tmp/lumen-spike-config` and the
keyfile was **truncated and rewritten at every shell start**, so a wallpaper chosen in Settings
would not have survived a restart anyway. It is `/var/lib/lumen/app-config` now, seeded once and
never rewritten, and the new `Appearance` service reads the background keys straight out of it.
Settings is therefore the wallpaper picker and the shell needs no UI of its own. The dusk landscape
stays up until a picture has actually decoded, so GNOME's `.jxl` and `.svg` wallpapers — which Qt
cannot read — leave the phone looking like Lumen rather than looking broken.

**Watching that file has to be polling.** A `QFileSystemWatcher` was the first attempt and never
fired once: the shell constructs `Appearance` before the app session has created the directory, and
a watch on a path that does not exist never attaches. Two stats every two seconds cost nothing.

**Night / Rose / Day are now choosable, in two places.** `Appearance` owns the theme, persists it in
`/var/lib/lumen/theme`, and still picks up a theme id written into `/tmp/lumen-theme` so the nested
laptop session can flip through all three. The stored choice beats `LUMEN_THEME`, which the unit
file always sets — otherwise the picker would forget itself at every restart. The three pills are in
the control panel under the sliders, and again in the power menu under a "Look" heading, because
that is where the owner went looking for them and a long press on power is quicker than opening a
panel.

**Double tap to sleep and to wake.** Blanking on this phone is the backlight and the DPU, not the
touch controller: the panel keeps digitising and Qt keeps delivering events while the screen is
"off". That meant every pocket touch was landing on whatever sat under the lock screen — so
`PowerManager` now swallows all pointer events while the screen is off, and reads the one gesture
that means wake: two taps in the same place within 400ms. Nothing in firmware needs enabling,
because the touchscreen was never asleep. Double tapping an empty part of home does the reverse,
through a `MouseArea` behind everything else so favourites and the rail see the tap first. Both are
verified against `bl_power` with the new `lumen-touch doubletap`, which exists because running `tap`
twice cannot produce a double tap — each run creates its own uinput device and waits over a second
for udev.

**Restart shell, and restart modem.** The power menu gained *Restart shell*: it asks systemd to
restart the unit over D-Bus, so the job is queued before the restart kills the process that asked,
and the container, the modem and audio all keep running. The control panel gained a **Modem** tile
that asks twice, like power off, and then runs `scripts/lumen-modem-restart.sh`. That exists because
`ofonod` crashes — a SEGV at 22:43 and an abort at 23:23 on 2026-10-17, both inside libgbinder's
radio plugin while decoding an IRadioConfig indication — and the ofono systemd restarts afterwards
often get only as far as the SIM's ICCID before logging "Querying PIN authentication state failed":
no `NetworkRegistration`, no signal, no calls. The script puts the RIL back first and ofono on top
of it, and deliberately never runs `cbd`, because rebooting a live CP is the one thing known to make
this worse (059). On the crash of 2026-10-17 even that was not enough — the SIM needed re-seating —
so the tile is a first thing to try, not a cure. **The crash itself is the bug worth chasing next.**

### 062 — Everything died at once because /apex was bound before the container, not after (2026-10-18)

After a reboot the phone had no sound, no Bluetooth and no modem. One cause for
all three: `/apex` is a symlink to `/android/apex`, and the container mounts a
fresh tmpfs there when it starts. `lumen-android-prepare` binds the extracted
bionic and ICU apex payloads into `/apex` **before** `lxc-start`, so the binds
either fail outright ("mkdir: cannot create directory
'/apex/com.android.runtime': Read-only file system" — `/android` is still the
read-only system image) or are hidden under the container's tmpfs seconds later.

`/system/bin/linker64` is a symlink into `/apex/com.android.runtime/bin`, so
with the bind missing **no Android binary can execute at all**: cbd fails with
the thoroughly unhelpful `cannot execute: required file not found`, and with it
the modem; PulseAudio's droid card and bluebinder are in the same boat. Three
subsystems, one dangling symlink.

Fixes, all installed: `scripts/lumen-android-apex.sh` re-does just the two bind
mounts and is called from `lumen-android.service` as an `ExecStartPost` after
the container is up; `lumen-modem-up.sh` checks for an executable `linker64`
and calls it rather than failing; and `scripts/lumen-radios-autostart.sh` now
starts the whole thing 20 s after the shell, so the phone comes up with its
radios without anyone tapping anything. That autostart is guarded: it writes a
marker before starting and clears it only after the phone has survived two
minutes, so a start that reboots the phone (DECISIONS 025) costs the radios on
the next boot, never a reboot loop.

**Also learned, the hard way: the RIL takes about two and a half minutes to
register its radio HAL.** ofono logs "[gbinder-radio] Connected to
android.hardware.radio@1.2::IRadio/slot1" at that point and not before, and
`NetworkRegistration` only exists afterwards. Three times tonight that
connection arrived and a restart of ofono ten seconds later threw it away. The
"Querying PIN authentication state failed" line appears on healthy boots too —
it is not the failure, it is just noise. **Start the stack once and leave it
alone for five minutes before concluding anything.**

With that done, and the SIM hot-inserted, the phone registered on UMTS at 84%
signal, Bluetooth came back (`hci0`) once `hci_vhci` was loaded and bluebinder
restarted, and PulseAudio's droid card reappeared after a restart.

**Verified on a clean boot (2026-10-18 00:48).** Nothing was tapped: the
autostart ran 20 s after the shell, the apex binds were made after the
container, `linker64` was executable, cbd booted the CP, and ofono registered
on **LTE** as "48" (MCC 272 / MNC 05) about three minutes in. Audio's droid
card was there, and Bluetooth needed `hci_vhci` plus a bluebinder restart --
`/etc/modules-load.d` lists the module but systemd-modules-load runs before our
module tree is usable, so the autostart now does the `modprobe` itself and
revives bluebinder if `hci0` is still missing.

**Don't force the bearer.** Setting `TechnologyPreference` to `lte` and cycling
the radio took a working registration to `unregistered` and it did not come
back for half an hour -- `Scan` then timed out, which is the RIL having given
up rather than the network being absent. Leaving the preference at `any` gives
LTE on this network anyway. And 5G is not reachable at all for now: ofono lists
`AvailableTechnologies: gsm, umts, lte` because the plugin is connected to
`android.hardware.radio@1.2::IRadio`, a HIDL interface that predates NR. 5G
would mean getting the plugin onto the AIDL radio interface -- the same
HIDL-vs-AIDL shape as everything else in this project.

### 063 — No CONFIG_USER_NS: one missing kernel option costs us Flatpak and the browser (2026-10-18)

GNOME Web would not open a page and Whatsie (installed from the store as a
Flatpak) would not start. Same cause, one line of kernel config: our kernel is
built **without `CONFIG_USER_NS`**, so `bwrap` cannot create a namespace and
dies with `Creating new namespace failed: Invalid argument`. WebKit sandboxes
every web process with bubblewrap, and Flatpak *is* bubblewrap, so both are
dead on arrival. `unshare --user` fails with EINVAL on the device, which is the
one-line way to confirm it.

This matters more than two apps: CLAUDE.md's app strategy is **Flatpak from
Flathub**, and none of it can run on this kernel. `CONFIG_USER_NS=y` belongs in
`kernel/lumen_defconfig`, with a `fastboot boot` test before any flash.

Until then, apps launch with `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1`
(launcher.h), which gets GNOME Web past the bwrap failure. That is a real
security regression and is recorded in SECURITY.md: web content runs with the
same privileges as the browser process, and the shell session runs as root.
It buys a browser until the kernel is rebuilt; it is not a resting place.

**Also fixed while in here:** `phosh-mobile-settings` declares
`OnlyShowIn=Phosh` and the shell only accepted `GNOME`, so a perfectly good
phone settings app was invisible; Flatpak's exported desktop files and icons
live under prefixes a system service has no `XDG_DATA_DIRS` for, so store-
installed apps never appeared in the rail (both fixed, Whatsie now shows with
its icon); and LibreOffice needed `libreoffice-gtk3` or soffice falls back to
X11 and exits with "Can't open display".

### 064 — CONFIG_USER_NS is KMI-safe, and it is in the kernel now (2026-10-30)

DECISIONS 063 ended with "`CONFIG_USER_NS=y` belongs in `kernel/lumen_defconfig`" and the open
question of whether it would break the phone's stock vendor modules, which is what the KMI-POISON
list in that file exists to prevent. It does not, and this is how that was established rather than
assumed.

**Static argument.** Every `CONFIG_USER_NS` `#ifdef` in the exported headers guards inline helpers
and prototypes -- `current_user_ns()` in `cred.h`, `make_kuid`/`from_kuid` in `uidgid.h`,
`seq_user_ns()` in `seq_file.h`, the projid helpers -- not a struct layout. Nothing moves in
`task_struct`, `cred` or `nsproxy`, which is exactly how SYSVIPC, FANOTIFY and NET_L3_MASTER_DEV
poison the KMI and why they stay off.

**Measurement.** Built the fragment, then diffed the exported-symbol CRCs in `Module.symvers`
against the previous build (the one running on the phone):

    CRC changed:   0 of 15,780 symbols
    removed:       0
    newly exported: 11  -- make_kuid, make_kgid, make_kprojid, from_kuid, from_kgid,
                           from_kprojid, from_kuid_munged, from_kgid_munged,
                           from_kprojid_munged, current_in_userns, __put_user_ns

Only additions, every existing CRC byte-identical, so the 304 stock modules still load. The 11 new
exports are themselves the proof the option took effect -- they exist only with user namespaces on.

**Gotcha worth remembering:** Kleaf's defconfig-fragment checker matches an option token *anywhere*
in the fragment file, including inside a comment, and then compares that comment line against the
real setting. A comment mentioning `CONFIG_USER_NS` next to `CONFIG_USER_NS=y` fails the build with
"actual ... expected ...". Comments in `lumen_defconfig` name an option without the `CONFIG_` prefix.

A flashable image is packed by `scripts/lumen-bootimg.sh` (new): our kernel + Lumen's ramdisk + the
cmdline `boot_a` actually carries (`loglevel=7 printk.devkmsg=on`), stamped with stock's AVB patch
level. That sequence previously existed only in shell history, which is a bad place for the one
command that stops KeyMint eating userdata.

Still to remove once the kernel is flashed and verified:
`WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS` in `shell/lumen-shell/launcher.h` (SECURITY.md).

### 065 — Why the phone feels sluggish: it is the software rasteriser, and a crash loop nobody saw (2026-10-30)

The owner's report was "animations are still sluggish -- are we on the GPU or still on the CPU?".
Measured with `scripts/lumen-perf-triage` (new) and a set of A/Bs on the device. Two separate
causes, one of them nothing to do with graphics.

**1. A HAL was crash-looping every 5 seconds, and systemd was dumping core each time.**
`vendor.usb-gadget-hal` (`/vendor/bin/hw/android.hardware.usb.gadget-service.gs101`) SIGABRTs the
instant Android init starts it; init restarts it; `systemd-coredump` writes a dump. On 2026-10-30
that was **31,662 coredumps and 4.1 GB of /var**, plus 1 GB of journal, with a core burnt on dumping
and `systemd-coredump` at the top of `ps` every few seconds. This is the same failure mode that
pulseaudio caused on 2026-10-15 ("that churn, not the GPU, was a real part of 'the phone feels
sluggish'"), and it went unnoticed because nothing watches for it. Fixed by shadowing the HAL's rc
file with the empty-file bind-mount that `lumen-android-prepare` already uses for the modem rc
files; Lumen drives USB through the host's own configfs gadget and never needed it. Guard added:
`/etc/systemd/coredump.conf.d/99-lumen.conf` caps coredump storage at 256 MB with KeepFree=2 GB, so
the next crash loop costs bounded disk instead of the rootfs.

**2. The graphics path is 100% CPU, and the frame cost is the rasteriser itself.**

- The GPU is **powered off and unused**: `/sys/devices/platform/1c500000.mali` reports
  `Power status: off`, `utilization: 0`, Mali-G78 20 cores r0p1, and nothing holds `/dev/mali0`.
- The cores are **not** the problem, which was the first hypothesis and it was wrong: governor
  `sched_pixel` on all three clusters, and during interaction every core sits near its ceiling
  (A55 1803 MHz, A76 1999 MHz, X1 2802 MHz). No cooling device above state 0. PSI cpu some
  avg10=1.55. Nothing is starved.
- Frame timing (`QSG_RENDER_TIMING=1`) during a drag: **frame 32-37 ms, of which swap 30-36 ms and
  render 0-3 ms**, `perWindowFrameDelta` 36-43 ms. Counting the shell's DRM ioctls with strace
  during a continuous drag gives **~17 commits/s**.
- `render=2ms` is a red herring: llvmpipe defers rasterisation to the flush, so the work lands in
  `eglSwapBuffers`. A gdb stack sample of the main thread mid-drag lands in **`pthread_cond_wait`
  inside `libgallium`** -- the GUI thread waiting for the llvmpipe worker threads to finish the
  frame. The 30 ms *is* the rasterisation of 1080x2400.
- llvmpipe already runs 8 worker threads; forcing 7 or 3 changes nothing (`LP_NUM_THREADS` is not a
  lever here). Total cost is about one core-equivalent per ~17 frames.

**Correction to DECISIONS 034.** That entry concluded "60-63 fps everywhere" from the QML
`FrameAnimation` counter. That counter ticks with the animation driver, not with presented frames --
034 itself noticed an idle second reading "15 fps", which is only possible if it ticks without
rendering. With the screen locked (nothing repainting at all) it still reports 60. **The shell has
never been measured at 60 fps; the real figure under interaction is 17-30.** Any future frame-rate
claim must come from frame timings or DRM commits, not from that counter.

**Measurement traps hit on the way, all of them worth knowing:**
- The lock screen renders nothing, so every measurement taken without unlocking reads as "no
  frames". Unlock first: tap the ring at 540,2080 then the PIN keys.
- `lumen-touch swipe` emits 24 moves and each invocation creates a new uinput device and waits for
  udev, so a loop of swipes is not continuous input.
- journald rate-limits a 60-line/s logger, so frame logs read as a handful of frames per second.
  `perWindowFrameDelta` survives the sampling; frame counts do not.
- The decon/dsim interrupt counters are **not** per-frame (about 0.06/s over 11 hours). They cannot
  be used as a frame counter, though DRM ioctl counts can.
- `echo 1234 | sudo -S bash script` prints its prompt on the first output line, so a filter on
  `^\[sudo` eats the script's first line too.

**Where this leaves the GPU work.** Nothing cheap is left: clocks are maxed, threads are saturated
at the right count, the wallpaper is already cached as a texture layer (`layer.enabled`), and the
remaining cost is the irreducible one of shading 2.6 M pixels in software. The two routes are fewer
pixels (render at half size and let the DPP scale, which the DPU plane can do and which
`lumen-drm-shim.c` is already positioned to help with) or the GPU through hybris EGL, for which
Droidian's **qt6-qpa-hwcomposer-plugin** is a real starting point that DECISIONS 026 did not know
existed. See HANDOFF item (i).

### 067 — The GPU is one bug away, and the bug is bionic's TLS under glibc (2026-10-30)

Picking up DECISIONS 026's "GPU acceleration later". The position is much
sharper now: **the Mali works under hybris right up to one fault**, and that
fault blocks every route, so it is the only thing worth fixing.

**What works.** A 90-line probe (`gltest.c`, in the scratchpad; rebuild it from
this entry if needed) gets, through libhybris with `EGL_PLATFORM=null`:

    EGL 1.5, vendor Android            GL_VENDOR:   ARM
    HYBRIS_native_buffer2: YES         GL_RENDERER: Mali-G78
    WL_bind_wayland_display: YES       GL_VERSION:  OpenGL ES 3.2 v1.r54p1
    EXT_image_dma_buf_import: no       vertex + fragment shaders compile

**What fails.** `glLinkProgram` aborts with `free(): invalid pointer` from
inside `libGLES_mali.so` — the same abort DECISIONS 026 hit, still exactly
reproducible. The backtrace is useless (the unwinder walks into a frame no
mapping covers), so it was chased by elimination instead.

**Ruled out, each measured, not argued:**
- `--enable-mali-quirks`, which Droidian builds without. It only kills the
  driver's `mali-hist-dump` thread; built with it, bluejay is unchanged.
- `HYBRIS_PATCH_TLS=1`. Our libhybris already carries Droidian's TLS patcher
  (`hybris_patch_tls_arch`), and it makes no difference, because that patcher
  rewrites only the GL TLS slots 3 and 4.
- pthread key 0 (our `rootfs/patches/libhybris/0001`). Real bug, correctly
  described upstream — bionic treats key 0 as "never created", hybris's
  `getspecific` hook copies that, and glibc hands key 0 to the first caller,
  which in a bare EGL client is the Mali driver. Fixing it did not fix the
  abort.
- Qt's hwcomposer QPA as a way round it: `qt6-qpa-hwcomposer-plugin` installs,
  is ABI-correct for our Qt 6.8.2, loads, and finds the HAL ("Samsung exynos
  hwcomposer module", API version 2) — then SIGBUSes in a **vndbinder** thread.
  The composer here is a passthrough shim onto
  `android.hardware.graphics.composer@2.4-service`, which does run in the
  container. Same underlying fault, one layer up.
- panfrost/panthor: not in our kernel at all, and `mali_kbase` owns the GPU.
  Not a route without a kernel driver, a DT change and Pixel power management.

**What the fault almost certainly is.** ravindu644's Mali series (patch 0001,
`Droidspaces-Mali`) documents it: Android 14+ libc++ calls bionic functions
(`__ctype_get_mb_cur_max` and friends) that read `tpidr_el0` slots bionic owns
— slot 1 (`pthread_internal_t`) and slot -1 (`bionic_tls`). Under a glibc
process those slots belong to glibc, so the reads land on NULL+0x820 and
corrupt memory, which surfaces later as a free of a pointer that was never
allocated. Their fix rewrites every `mrs xN, tpidr_el0` in `libc.so`, `libm.so`
and `libdl.so` into an `adrp` at a two-page fake TCB. Our vendor blobs are
Android 16, so this applies to us with room to spare. It also explains why our
existing patcher, which only touches the GL slots, changes nothing.

**Decision: adopt that series rather than reinvent it**, as a pinned patch
series in `rootfs/patches/libhybris/` (CLAUDE.md: reuse first, patches as a
series, pin versions). Base `91f805b`, which is both Droidian's
`feature/next/lindroid-drm` head here and the guide's stated base.

**Second route, kept warm.** The vendor ships `vulkan.mali.so` and Mesa 25.0.7
ships `zink_dri.so`, so Mesa Zink on Mali's Vulkan is a real alternative — and
architecturally the better one, because it hands the compositor a normal Mesa
EGL with `EXT_image_dma_buf_import`, the extension whose absence killed both
wlroots (026) and any Qt dmabuf path. Patches 0005-0023 of the same series are
largely the Vulkan/dmabuf plumbing for exactly this. If the TLS fix lands, try
GLES through the hwcomposer QPA first (fewer moving parts); if it does not,
Zink is the fallback and does not need the hwcomposer at all.

**Build notes that cost time to rediscover** are in
`rootfs/patches/libhybris/README.md`: a self-built libhybris defaults its
Android library path to `/vendor/lib64:/system/lib64` with no `/android`
prefix, and the blob's libc++ then goes missing with
`cannot locate symbol _ZNSt3__113__hash_memoryEPKvm`.

### 068 — Lumen becomes NetHunter Pro for bluejay: Kali userland, Phosh, our boot chain (2026-11-03)
**Decision:** Replace the Droidian/Debian-trixie userland with **Kali rolling arm64 + Phosh +
the NetHunter tool set**, and retire the custom Qt/QML tile shell. The kernel, the Halium initrd,
the LXC Android container and every HAL fix we made (Trusty load order, AoC audio, RIL/ofono
telephony, NCM USB networking) stay exactly as they are. Maintainer's call, made with the costs
below on the table.

**What this is not:** there is no NetHunter Pro image for the 6a, and there cannot easily be one.
NetHunter Pro is a **mainline-Linux** distribution — Kali's own description is "Pure Kali Linux for
Mainline devices like PinePhone/Pro and QCOM Devices", and all eight supported devices (PinePhone,
PinePhone Pro, Poco F1, OnePlus 6/6T, Nothing Phone 1, Mi MIX 2S, SHIFT6mq) are mainline ports with
real DRM/KMS. The 6a is Tensor `gs101` with no usable mainline support, and DECISIONS 001 put a
mainline port out of scope. So this is "NetHunter Pro's userland on Lumen's Halium boot chain",
assembled by us, not an upstream image we flash.

**Why it is feasible at all:** NetHunter Pro's build scripts
(`gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-pro`, debos recipes forked from
Mobian) expose a **device-independent rootfs variant**: `build.sh -v rootfs -a arm64` runs
`rootfs.yaml`, which ends in `action: pack` and emits `rootfs-rolling-arm64.tar.xz`. Their
`image.yaml` is the part we throw away — it only does partitioning and installs a mainline kernel.
That split means we reuse their package set verbatim and graft our own device adaptation on top,
per CLAUDE.md's reuse-first rule. Upstream pinned at commit `82b0e38`.

**Precedent for the graft:** upstream already blends two archives — Kali rolling plus **Mobian**
(`mobian-base`, `mobian-phosh`, and `scripts/setup-apt.sh` pins `alsa-ucm-conf`, `libqrtr1`,
`qrtr-tools`, `protection-domain-mapper` to Mobian at priority 700 over Kali's 600). We need the
same pattern for a third archive, `releases.droidian.org`, to supply the hybris layer: libhybris,
libgbinder, lxc-android, `ofono-binder-plugin`, bluebinder, `adaptation-hybris-api33`.

**Known costs, accepted:**
- **The tile shell is retired.** Stage 5's lock screen, status bar, keyboard, tiles, power menu and
  session logic (DECISIONS 030-033, 060, 061) stop shipping. Phosh replaces them, which is what
  NetHunter Pro actually looks like. The code stays in `shell/` and in git history.
- **Audio must be rebuilt.** Our two `pulseaudio-modules-droid` patches (DECISIONS 048, 049) are
  against upstream 14.2.103. PulseAudio modules are ABI-locked to their server version, and Kali
  rolling tracks Debian testing, so the patches must be forward-ported against whatever PA version
  Kali ships — and if Kali defaults to PipeWire, PulseAudio has to be forced, because droid audio
  via hybris has no PipeWire equivalent.
- **ABI skew generally.** Droidian 101 is built for Debian trixie; Kali rolling is not trixie.
  Expect to re-debug anything linking glibc/glib/libpulse, i.e. the modem and audio paths we just
  got working.
- **Mobian vs Droidian overlap.** Both are Debian mobile derivatives shipping Phosh tweaks; the
  pinning has to keep Mobian's mainline-oriented bits (`qrtr-tools`, `alsa-ucm-conf`) from
  displacing the hybris equivalents.

**The capability caveat, independent of distro:** the 6a is a weak NetHunter host. Wi-Fi is
`bcmdhd4389` (Broadcom BCM4389, Android vendor driver) — no monitor mode, no packet injection, and
nexmon does not cover the 4389 generation. The NetHunter answer is an external USB-C adapter, which
needs OTG host mode plus `rtl88xxau`-class drivers in our kernel. That work is identical under
either userland and is the real gate on this being a pentest phone, not the distro swap.

**Alternatives considered:** (a) Kali tools in a systemd-nspawn/distrobox container on top of
Lumen — an evening's work, zero risk to calls/audio, keeps the tile shell, but not NetHunter Pro;
(b) Kali rootfs keeping our tile shell — same rootfs risk, keeps Stage 5, but diverges from
NetHunter Pro's UX; (c) mainlining gs101 — the only route to real NetHunter Pro, rejected again
for the reasons in 001.

**Fallback:** `~/lumen-work/userdata/userdata-sparse.img` is the last known-good Lumen userdata and
stays flashable. Stock boot lives in `~/lumen-work/factory/`.

### 069 — Deploy by renaming a file, not by flashing userdata (2026-11-03)
**Decision:** Install NetHunter Pro as a **second rootfs image beside the first** on the existing
userdata filesystem and switch by renaming, instead of `fastboot flash userdata`. Assemble the
image **on the phone**, not on the build laptop. `scripts/deploy-nethunter.sh`.

**What we found.** Looking at the live phone (2026-11-03, over the NCM gadget):

    /dev/sda27 on /userdata   ext4 rw   109G, 73G free
    /dev/loop0 on /                     <- /userdata/rootfs.img  (51.5G file, 11G used)
    /userdata/android-rootfs.img        437M, the Halium 16 GSI

The running system can see and write the filesystem that holds its own root, because that root is
just a file on it. So the new userland does not have to replace the old one atomically from
fastboot -- it can be built next to it and selected by name.

**Why this is better than flashing:**
- **Nothing is wiped.** `fastboot flash userdata` destroys the working Lumen install. That install
  is not reproducible from `~/lumen-work/userdata/userdata-sparse.img`: that image is from
  2026-10-10 and predates the AoC audio work (048/049), the whole modem chain (055-059), the shell
  install, and `/var/lib/lumen` state. The real fallback is the live image, and this keeps it.
- **Rollback is two renames**, from a shell on the phone. If the new root does not boot far enough
  to give one, the initrd's panic rescue serves telnet on 192.168.2.15 (rootfs/README.md);
  `fastboot boot` of a known-good image is the backstop. The boot chain is untouched either way,
  because this pivot does not change the kernel or initrd.
- **It solves the build host's disk problem.** The phone has 73G free; the laptop had ~25G after
  reclaiming (DECISIONS 068). Assembling on the phone means the laptop only ever holds the
  compressed tarball, and the image can be sized generously (16G default) rather than squeezed.
- **The GSI is already there.** `/userdata/android-rootfs.img` is reused in place instead of being
  transferred again, and copied into the new image for the LXC config's benefit.
- `scripts/make-userdata.sh` is therefore **not needed** for this deployment path. It stays for
  flashing a from-scratch image.

**Safety shape:** assembly is non-destructive and refuses to overwrite an existing
`rootfs-nethunter.img`; the rename is a separate `--switch` run behind a typed confirmation. sudo on
the phone goes through `ssh -t` so the password is typed by the operator, or `PHONE_SUDO_PASS` for
unattended runs.

**Alternatives:** (a) `fastboot flash userdata` with the image wrapped by `make-userdata.sh` -- the
original plan, wipes the fallback and needs the laptop to hold a 12G intermediate; (b) a second
userdata partition -- there isn't one, and repartitioning a device-unique layout is exactly what
CLAUDE.md rule 3 forbids; (c) dual-boot via two boot slots -- the initrd hardcodes
`/userdata/rootfs.img`, so the slot would not select the userland anyway.

### 070 — Kali cannot be the base: libhybris is locked to glibc 2.41 (2026-11-04)
**Decision:** Supersede DECISIONS 068's "Kali rolling as the base system". Keep **Droidian as the
base** (it has the glibc libhybris requires) and run **Kali NetHunter Pro's userland in a chroot**
beside it. The Phosh switch is kept as a goal but is **not achieved** -- see below.

**The blocker, measured not guessed.** Droidian's `libhybris-common1` declares:

    Depends: libc6 (>> 2.41), libc6 (<< 2.42), libgcc-s1 (>= 4.2), libstdc++6 (>= 11)

That is an exact pin to glibc 2.41.x. It is hand-written, not generated: `dpkg-shlibdeps` only ever
emits lower bounds, so an upper bound is a deliberate statement that the binary is valid against one
glibc only. libhybris implements a bionic-compatible linker/TLS shim and reads glibc's private
pthread TLS layout, which is the same area as the open GPU bug in DECISIONS 067 and our
`0001-never-hand-out-pthread-key-0.patch`. Checked every Kali branch:

| | libc6 |
|---|---|
| kali-rolling | 2.43-7 |
| kali-dev | 2.43-7 |
| kali-last-snapshot | 2.43-4 |
| the phone (Droidian 101) | **2.41-12** |

None satisfies `<< 2.42`, and glibc cannot be downgraded under a Kali system without breaking every
package built against 2.43. Droidian themselves have not moved past 2.41. So a Kali base would mean
porting libhybris's TLS shim to glibc 2.43 — and libhybris is the foundation of the GPU, the HALs,
audio and the modem, i.e. everything that currently works. Not a weekend's work, and not something
to attempt while 067 is open.

Static dependency analysis also flagged the two conflicts 068 predicted (`pulseaudio` 17.0 vs 14.2,
`ofono` 2.19 vs 1.29), but those are survivable; the glibc pin is not.

**What this means for the plan.** Stage 1 of `scripts/make-nethunter-rootfs.sh` is still exactly
what we want and it **succeeded**: upstream's device-independent recipe produced
`rootfs-rolling-arm64.tar.xz` (933 MB, Kali rolling + Phosh + `kali-linux-core` + `nethunter`).
Its role changes from "the new base system" to "the tooling root". **Stage 2 (the hybris graft) is
abandoned** -- `rootfs/nethunter/bluejay-hybris.yaml` and the Droidian apt pinning cannot work and
are kept only as the record of why. Deployment by renaming (DECISIONS 069) is likewise not needed
for this shape, though the finding about `/userdata` stands and `userdata-sparse.img` is still not a
real fallback.

**Phosh: not achieved, and honestly characterised.** Droidian ships a complete Phosh 0.49 on the
device (`phoc` 0.47, `droidian-phosh-phone`, `phosh-mobile-settings`, `phosh-osk-stub`), masked
since 2026-10-30 when `lumen-shell` became the session. Four faults were found and three fixed:
1. `ExecStart=capsh --noamb -- -c "exec /usr/bin/phosh-session"` -- **capsh (`libcap2-bin`) is not
   installed**, so the unit exited before phoc ran.
2. The unit does a getty-style VT handover (`StandardInput=tty-fail` on `/dev/tty7` with
   `TTYVHangup` + `TTYVTDisallocate`), which **kills phoc with SIGHUP** before it logs a line
   (`ExecMainCode=2`/CLD_KILLED). It reads as a silent success.
3. libseat's builtin backend opens `/dev/tty7` by path; that node is `crw------- root:tty`, so the
   `droidian` user cannot, and phoc parks at "Waiting for a session to become active". Running as
   root clears it.
4. **Unfixed:** with all of the above resolved, phoc initialises the DRM backend on `card0`
   (2 CRTCs, 6 planes), builds the pixman renderer, prints "Linux dmabuf support unavailable" and
   then **stalls before creating the Wayland socket**. The `-E` child never runs, no `wayland-0`
   appears anywhere under `/run`. Reproduced identically from a systemd unit, a transient
   `systemd-run` unit and by hand; with and without the `libinput` backend; as root and as
   `droidian`; with `EGL_PLATFORM` present and absent. Note `20-wlroots-hwc-env.conf` forces
   `EGL_PLATFORM=hwcomposer` and `60-lumen-drm-pixman.conf`'s `UnsetEnvironment=` does **not**
   reliably cancel an `Environment=` from an earlier drop-in (`systemctl show` still lists it) --
   worth knowing, but clearing it did not fix the stall.

   Suspects, in order: Droidian's phoc 0.47 is built against
   `libhybris-hwcomposerwindow`/`libhwc2` and the DRM+pixman path is not one they ship or test;
   phoc 0.47 against phosh 0.49 is a **version mismatch**; and this DPU needs the framebuffer
   rewrites from DECISIONS 027 (declare pitch/4 wide, byte-reversed `BA24` fourcc, hibernation off),
   which `lumen-drm-shim.so` applies to `drmModeAddFB2` but which phoc may never reach.
   `scripts/.../lumen-phosh.service` on the device records the working invocation; it is installed
   but **disabled**.

The phone therefore still boots `lumen-shell`, which is active and enabled, with audio, the modem
and the Android container all up. The tile shell is **un-retired for now** by necessity: it is the
only working session.

**Alternatives:** (a) port libhybris to glibc 2.43 -- the only route to a true Kali base, deep and
risky; (b) Kali base with a Droidian chroot for the compositor -- does not work, hybris EGL has to
be in the compositor's own process; (c) what we did.

### 071 — Monitor mode on bcmdhd4389, measured on device (2026-11-04)
**Correction first.** DECISIONS 068 and `rootfs/nethunter/README.md` asserted that the 6a's Wi-Fi
"has no monitor mode" and that "nexmon does not cover the 4389 generation". The first half was
stated more confidently than the evidence supported. Measured on the device:

    iw phy phy0 info -> Supported interface modes:
        * IBSS  * managed  * AP  * monitor  * P2P-client  * P2P-GO  * P2P-device

The driver **does advertise monitor**, and `iw phy phy0 interface add mon0 type monitor` **succeeds**
and the interface comes up.

**But it does not work.** Three measurements, taken with `wlan0` associated (192.168.1.38):
- `iw dev mon0 info` reports **`type managed`** -- the driver accepted the monitor request and
  silently created a managed interface.
- `tcpdump -i mon0` reports **`link-type EN10MB (Ethernet)`**, not `IEEE802_11_RADIO`. A working
  monitor interface delivers radiotap-encapsulated 802.11 frames; Ethernet framing means raw frames
  are not reaching userspace.
- **0 packets captured** over two attempts (6 s and 8 s).
- `iw dev mon0 set channel 6` fails with `Device or resource busy (-16)`.

This is the textbook Broadcom **FullMAC** pattern: the MAC runs in firmware, nl80211 advertises
modes the firmware will not actually honour, and no raw-frame path exists. Creating and deleting
`mon0` was non-destructive -- `wlan0` kept its address and internet throughout.

**One variable left untested:** every measurement above had `wlan0` associated, and a FullMAC chip
cannot be on two channels at once, which is also why `set channel` returned `-16`. Bringing `wlan0`
down first could in principle change the result. Not tested, because the phone was in use.

**Conclusion unchanged, reason corrected:** the practical answer for 802.11 work on this device is
still an **external USB-C adapter** (`rtl88xxau`-class) plus OTG host mode and those drivers in our
kernel. The blocker is firmware behaviour, not a missing nl80211 mode. The nexmon claim in 068 was
not verified either way and should be treated as unproven rather than as fact.
