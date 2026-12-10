# CLAUDE.md — Lumen (Pixel 6a Linux Phone OS)

This file gives Claude Code the context for this repository. Read it fully before making changes.
Deeper detail lives in `docs/` — read the relevant file before working in that area.

| Doc | Read before… |
|---|---|
| `docs/ARCHITECTURE.md` | touching any layer of the stack |
| `docs/ROADMAP.md` | picking up work or deciding what's in scope |
| `docs/SECURITY.md` | anything security-related, config hardening, boot chain |
| `docs/DECISIONS.md` | proposing a change to a past decision (and append new ones here) |

---

## 1. What this project is

A **lightweight, security-focused Linux phone OS for the Google Pixel 6a** (codename `bluejay`, SoC Google Tensor / `gs101`).

- **Audience:** privacy enthusiasts, security people, tinkerers — people who accept the trade-offs (no tap to pay, no Play Integrity apps).
- **Not a goal:** replacing Android for mainstream users.
- **Philosophy:** integrate, don't reinvent. Reuse existing open-source components wherever they work; our value is in choosing, hardening, integrating and polishing them.
- **Name:** **Lumen** (see `docs/DECISIONS.md` 009). Use `lumen` for package, binary and service names (e.g. `lumen-shell`).
- **Maintainer:** solo developer (Rishi, GitHub `RishiRats`), working evenings/weekends. Prefer simple, maintainable solutions over clever ones.

## 2. Stack at a glance

| Layer | Choice |
|---|---|
| Kernel | Pixel 6a Android vendor kernel (downstream), with Halium-required configs |
| Hardware bridge | Halium + libhybris (vendor blobs run in a minimal Android container) |
| Base system | Debian/**Droidian** (it carries the glibc 2.41 libhybris is pinned to). Kali NetHunter Pro's userland runs in a **chroot** beside it (DECISIONS 070, superseding 068) |
| Shell + compositor | **Custom Qt/QML tile shell** on Qt Wayland Compositor (DECISIONS 008). Switching to Phosh was attempted and is **not working**: phoc stalls before creating its Wayland socket on the DRM+pixman path (DECISIONS 070) |
| Pentest tooling | `kali-linux-core`, `nethunter`, `hijacker`, `kalitorify` etc., inside the Kali chroot at `/userdata/kali-rootfs`; entered with `lumen-kali` |
| On-screen keyboard | Qt Virtual Keyboard inside the tile shell |
| Updates | OSTree immutable root (atomic, rollback) |
| Native apps | Flatpak / Flathub, curated for mobile (GTK4/libadwaita, KDE Kirigami) |
| Web apps | GNOME Web (Epiphany) web apps with isolated profiles; Chromium optional |
| Push notifications | UnifiedPush (user-chosen server, e.g. ntfy) |
| Messaging | Self-hosted Matrix + mautrix bridges, one Matrix client |
| Android apps | **Not included by default.** Optional, off-by-default compatibility mode is an open question (see DECISIONS.md) |

## 3. Hard rules for Claude Code

### Device safety — never skip these
1. **Never run `fastboot flash`, `fastboot erase`, `fastboot flashing lock`, or any partition-writing command without explicit confirmation from the user in that session.** Print the exact command and wait.
2. **Never relock the bootloader** unless a custom AVB key has been enrolled AND the flashed images are verified to be signed with it. Relocking with unsigned/mismatched images can brick the device.
3. **Never touch `persist`, `efs`, `modem`, or other device-unique partitions** except to back them up. Losing these can lose IMEI / radio calibration permanently.
4. Before the first flash of any new stage, confirm a backup of device-unique partitions exists (see `docs/ROADMAP.md`, Stage 1).
5. Prefer `fastboot boot <image>` (temporary boot) over flashing when testing kernels/boot images.
6. **Never flash an older bootloader.** The 6a's bootloader has an anti-rollback counter (raised by the Android 13 update); flashing a bootloader below it can hard-brick the device. Only flash vendor/bootloader images at or above the device's current version. The spare 6a is on **Android 16, build `CP1A.260405.005`, bootloader `bluejay-16.4-14548185`** (DECISIONS 014): never flash anything older, and don't accept Android 17 OTAs on it.

### Engineering rules
- **Reuse first.** Before writing a component, check whether Halium, Droidian, postmarketOS, Phosh, GNOME, KDE, or Debian already provide it. Explain why if you choose to write something new.
- **Pin versions** of all upstream dependencies (git commits/tags, package versions). Keep forks rebasable — patches as a series, not a diverged tree.
- **No custom app framework or SDK.** Apps target GTK, Qt/Kirigami, or the web.
- **No Waydroid in the default image.** Don't add Android compatibility layers without a decision recorded in `docs/DECISIONS.md`.
- **Out of scope — don't attempt:** tap to pay / NFC payments, Play Integrity spoofing, Google Wallet, Titan M2 integration, a full mainline kernel port (individual mainline experiments are fine as side tasks).
- **Security changes** must update `docs/SECURITY.md` (threat model / controls table).
- **Record decisions:** any architecture-level choice gets an entry in `docs/DECISIONS.md`.
- **Secrets:** never commit AVB/signing keys, Matrix credentials, or tokens. Keys live outside the repo; reference them by path/env var.

### Metro-style UI rules
*Briefly retired by DECISIONS 068; back in force under DECISIONS 070, because
the tile shell is the only session that actually works on the device.*
- Follow the design language in `docs/ARCHITECTURE.md` → "Shell design language".
- **Use the design language, never Microsoft's assets:** no Microsoft icons, wallpapers, sounds, the Windows logo, or Segoe UI. Use **Selawik** (Microsoft's open-source, OFL-licensed Segoe-compatible font) or another open font.
- **Don't call it "Metro"** in code, UI or marketing (Microsoft dropped the name after a trademark dispute). Internal name: "tile UI".
- **Live tiles must not depend on app developers.** Tiles get live content from system data, freedesktop notifications, Matrix unread counts, and our own apps only.
- **The shell is privileged code** (it is the compositor and the lock screen). Changes to authentication, screen capture, input or window access must follow `docs/SECURITY.md`.
- The shell must be developable **nested on the Fedora laptop** (running inside a desktop Wayland session) so UI work doesn't need the phone.

### Style
- Shell scripts: `bash`, `set -euo pipefail`, shellcheck-clean.
- Prefer small, well-commented scripts over large opaque ones.
- Commit messages: conventional commits (`feat:`, `fix:`, `docs:`, `build:`, `sec:`).

## 4. Build host

- Developer machine runs **Fedora** (uses `dnf`; `podman` available).
- Builds should run in a **container** (podman/Docker) so they're reproducible and don't depend on host packages.
- Target architecture: `arm64` / `aarch64`.

## 5. Proposed repository layout

```
.
├── CLAUDE.md
├── docs/
│   ├── ARCHITECTURE.md
│   ├── ROADMAP.md
│   ├── SECURITY.md
│   └── DECISIONS.md
├── kernel/          # defconfig fragments + patch series for the bluejay kernel
├── halium/          # Halium system image config, device adaptation
├── rootfs/          # Debian rootfs build recipes (Droidian-based)
├── shell/           # Custom Qt/QML tile-UI shell + compositor (start screen, app list, lock screen, action center, notifications)
├── security/        # AppArmor profiles, nftables rules, sysctl, hardened_malloc integration
├── apps/            # Default app list, web-app manifests, own apps (e.g. TFI bus app)
├── ostree/          # OSTree repo config, update tooling
├── scripts/         # build, flash (with confirmation prompts), backup helpers
└── container/       # build container definition
```

Create directories as stages need them — don't scaffold empty trees up front.

## 6. Current status

- **Stage:** 1 **DONE 2026-10-15** — boots to Debian, `ssh droidian@10.15.19.82` over USB (see `milestone.txt`). Next: Stage 2, starting with `lxc@android` failing to start. (started 2026-10-10). Stage 0 done: shell base chosen (DECISIONS 008), apps decided (011), research in 010.
- **Device (spare 6a):** Android 16 `CP1A.260405.005`, bootloader **unlocked**, stock otherwise. Device-unique partitions **backed up and verified** 2026-10-10 (`~/lumen-backups/` + `/mnt/lumen/backups/`), so flashing is now allowed per rule 4, with per-command confirmation (rule 1). Factory image + stock images are kept in `~/lumen-work/factory/` (the USB disk is unreliable).
- **Kernel:** Lumen kernel builds (`scripts/kernel-build.sh`) and boots via `fastboot boot` with the phone's stock modules (304/313; Wi-Fi, BT, sensors OK). **Always stamp boot.img with stock's patch level** (`scripts/kernel-bootimg.sh`, done by the build script), or KeyMint locks userdata. See `kernel/README.md`.
- **2026-10-14:** the spare took the Android 17 OTA and was relocked, wiping all Lumen images. Restored to
  `CP1A.260405.005` / `bluejay-16.4-14548185`, bootloader unlocked again (DECISIONS 019). `ap-ar-s` stayed at 3
  across 16↔17, so rule 6's ceiling is unchanged. **After every wipe, turn off Automatic system updates in
  Developer options** — a factory flash re-enables it.
- **2026-10-15 (later):** the phone **boots Lumen from the power button**. `boot_a` now holds
  `boot-lumen-real.img` and `lumen-shell.service` starts the shell as the session (phosh masked;
  installer `scripts/install-shell-service.sh`, shell at `/opt/lumen-shell`). **There is no Android
  recovery while this image is flashed** -- recovery lives inside boot on the 6a -- so recovery means
  the bootloader (Vol-Down + Power) and reflashing stock boot from `~/lumen-work/factory/`.
  The shell runs real apps (Settings, Text Editor, Firefox), in their phone layouts, with
  notifications, a status bar that avoids the hole-punch camera, its own on-screen keyboard, a lock
  screen (PAM) and the power key. See DECISIONS 030-033. Known broken: Firefox ignores touch and the
  keyboard, Settings is slow to appear (ModemManager activation timeout), pulseaudio crash-loops, and
  the GPU is still llvmpipe.
- **2026-10-17:** Trusty IPC, GSA and the AoC were blocked by **our own module load order**, not by
  the secure side: `trusty-ipc.ko` must load before `trusty-virtio.ko` or the TEE refuses the virtio
  descriptor (DECISIONS 046). Fixed in `scripts/make-initrd.sh`, **flashed to `boot_a`** and verified
  on a clean boot: `/dev/trusty-ipc-dev0` appears, the trusty IRQ fires, GSA opens TrustZone
  channels and the AoC attaches. Audio and sensors therefore do **not** need a custom AVB key or a
  relocked bootloader, and the Stage 6 relock experiment is not required to unblock them.
- **2026-10-17 (later): Lumen has sound.** The AoC firmware is requested by `lumen-aoc.service`
  (`aoc_autoload_firmware` defaults off), and two patches to `pulseaudio-modules-droid` let the HAL
  open an output stream: the 6a's output ports offer `PCM_FLOAT` only, which the module could not
  express (DECISIONS 048, 049; series in `rootfs/patches/pulseaudio-modules-droid/`). The HAL then
  does the amp bring-up itself -- it routes the AoC and boots both cs35l41 DSPs, which hand-set
  mixer controls never achieved. Speaker and microphone both work, PulseAudio runs as root via
  `lumen-pulseaudio.service` (the shell is root, so that is the only instance it can reach), and the
  shell's volume control is live. Caveat: we build **upstream** 14.2.103 while Droidian ships a fork
  of it, so an apt upgrade will overwrite our module; originals in `/var/backups/lumen-padroid-orig/`.
- **2026-10-17 (evening): the phone makes and receives calls**, tested on the owner's own SIM --
  registered on LTE ("48", MCC 272/MNC 05), full SIM read, incoming and outgoing calls connecting
  with **good audio both ways** and no extra work for in-call routing (DECISIONS 055-059). The chain
  is `cbd -t s5100sit` -> `rfsd` -> generated linkerconfig -> `rild_exynos` -> ofono with upstream
  AIDL plugins -> `gnome-calls --daemon`. Bluetooth works too (`hci0`, DECISIONS 053), and the shell
  now starts `gnome-calls` and `gsd-rfkill` itself. Known broken: every call leaves an unremovable
  card in Recents; a CP reboot breaks SIM init until the SIM is re-seated; mobile data returns
  `NotImplemented`; no cellular indicator or data toggle in the shell.
- **2026-10-17 (late):** the shell is daily-driveable: status bar that fits beside the camera
  (clock+battery left, cellular+Wi-Fi right), wallpaper from Settings' Appearance panel, Night/Rose/Day
  pickers, double tap to sleep/wake, *Restart shell* in the power menu and a **Modem** tile that runs
  `lumen-modem-restart` (RIL then ofono, never cbd). App settings now persist in
  `/var/lib/lumen/app-config`, the theme in `/var/lib/lumen/theme`. Open: **ofonod crashes** inside
  libgbinder's radio plugin and comes back without the SIM ("Querying PIN authentication state
  failed") -- re-seating the SIM is the only cure found. DECISIONS 061.
- **2026-10-30:** the sluggishness is measured, not guessed (DECISIONS 065). Two causes:
  `vendor.usb-gadget-hal` had been SIGABRT-looping every 5 s since boot, with **31,662 coredumps /
  4.1 GB** written by systemd-coredump (fixed by shadowing its rc in `lumen-android-prepare`, with a
  256 MB coredump cap as a guard); and the graphics path costs **30+ ms of llvmpipe rasterisation per
  frame**, giving 17-30 fps under interaction. The cores are fine (sched_pixel, all clusters near
  their ceiling, no throttling) and the GPU is powered off and unused. **DECISIONS 034's "60 fps" was
  wrong** -- that counter ticks even with the screen locked. `scripts/lumen-perf-triage` collects the
  whole picture in one pass. `CONFIG_USER_NS=y` is in the kernel and verified KMI-clean (0 of 15,780
  CRCs changed, DECISIONS 064); the image is packed but **not yet flashed**.
- **2026-11-03: the project pivots to NetHunter Pro** (Kali rolling + Phosh) for bluejay, keeping
  our kernel, Halium initrd, Android container and every HAL fix; the custom tile shell is retired
  (DECISIONS 068). There is no upstream image for the 6a and there cannot easily be one --
  NetHunter Pro is a mainline-Linux distro and all eight supported devices are mainline ports -- so
  we reuse upstream's **device-independent** rootfs variant (`build.sh -v rootfs -a arm64`, debos,
  pinned at `82b0e38`) and graft the hybris layer on. New: `rootfs/nethunter/` (recipe, apt
  pinning, keyring, in-chroot setup) and `scripts/make-nethunter-rootfs.sh` (3 stages). Verified:
  debos+KVM works in rootless podman; the Droidian archive is reachable **only** at
  `http://releases.droidian.org/snapshots/101.20251130/` (the archive root 403s, HTTPS is closed,
  and `apt-transport-droidian` can't be bootstrapped from Kali), and our extracted keyring gives a
  **good signature** on that snapshot's InRelease. **Not yet built.** Deployment will **not** flash: the phone's root is a loop
  file on a writable `/userdata` (73G free), so the new image is assembled on the phone beside
  the old one and selected by renaming, keeping the live Lumen install as the rollback
  (DECISIONS 069, `scripts/deploy-nethunter.sh`). `userdata-sparse.img` is **not** a real
  fallback -- it predates audio, the modem chain and the shell. Two known ABI
  conflicts to settle at apt-solve time: Kali ships PulseAudio **17.0** vs Droidian's **14.2**
  (module-droid is ABI-locked to its server) and oFono **2.19** vs **1.29** (binder plugin ABI) --
  i.e. audio and telephony, the two things that just started working. First attempt takes both
  stacks wholesale from Droidian; fallback is forward-porting DECISIONS 048/049. Disk was the
  blocker and is resolved: ~10 GB of regenerable artifacts reclaimed (kernel build output, the
  duplicate factory zip, `lumen-work/droidian`, `lumen-rootfs.img`), leaving ~23 GB. Two build-host
  gotchas worth remembering: debos takes its working dir from `$TMPDIR`/`SCRATCHPAD_DIR` and
  defaults to `/tmp`, which is a 7.5 GB **tmpfs** here; and SELinux blocks the container from
  executing the recipe tree until it is relabelled (`chcon -Rt container_file_t`, no root needed).
- **2026-11-04: the NetHunter Pro pivot hit a hard wall, and settled into a workable shape.**
  Kali **cannot** be the base system: Droidian's `libhybris-common1` declares
  `libc6 (>> 2.41), libc6 (<< 2.42)` -- a hand-written exact pin, because libhybris reads glibc's
  private pthread TLS layout -- while **every** Kali branch ships glibc 2.43 (rolling/dev 2.43-7,
  last-snapshot 2.43-4) and the phone has 2.41-12. A Kali base would mean porting libhybris's TLS
  shim, i.e. risking the GPU, HALs, audio and modem, with DECISIONS 067 still open. So: Droidian
  stays the base and **Kali runs in a chroot** at `/userdata/kali-rootfs`, entered with
  `lumen-kali` (DECISIONS 070, superseding 068). Stage 1 of the build pipeline succeeded and is
  still used -- `rootfs-rolling-arm64.tar.xz`, 933 MB, Kali rolling + Phosh + `kali-linux-core` +
  `nethunter` -- but stage 2's hybris graft is abandoned.
  **Phosh is not working.** Three faults fixed (capsh/`libcap2-bin` missing; the unit's getty-style
  VT handover SIGHUPs phoc before it logs; libseat builtin cannot open root-owned `/dev/tty7` as
  the `droidian` user), but phoc then initialises DRM on `card0` and **stalls before creating the
  Wayland socket** -- reproduced every way tried. Suspects: Droidian's phoc 0.47 is built for
  hwcomposer and does not ship a DRM+pixman path, it is version-mismatched against phosh 0.49, and
  this DPU needs DECISIONS 027's framebuffer rewrites. **The phone still boots `lumen-shell`**
  (active and enabled), with audio, modem and the Android container up.
- Update this section as stages complete.

## 7. Open questions to verify before Stage 1

Findings are recorded in `docs/DECISIONS.md` 010.
- [x] Pixel 6a end of Google security-update support → **July 2027** (Google's support table).
- [x] Which Halium version matches the 6a's current vendor image → **`halium-16.0`**: the spare 6a was downgraded to Android 16 `CP1A.260405.005` (DECISIONS 014).
- [ ] Whether Droidian tooling supports Halium 16 (only Halium 12 support is confirmed); ask the Droidian community.
- [x] Existing Halium/Droidian/Ubuntu Touch work for Tensor (`gs101`) → **LuneOS has a bluejay Halium 16 kernel/boot port** (`luneos-bootimg-bluejay`, no UI yet): reuse its findings (DECISIONS 016). No Droidian/Ubuntu Touch port found.
- [ ] Whether custom AVB keys can verify a non-Android boot image on the 6a → `avb_custom_key` is supported (other custom OSes relock with it). Signing a Halium/Debian image is untested; this stays a Stage 6 on-device experiment.
- [ ] Whether the NFC HAL works through Halium → can only be tested on device (Stage 2+).
- [x] Shell compositor base → **Qt Wayland Compositor**, confirmed by the nested spike (DECISIONS 008).
- [x] Whether the Halium/libhybris GPU stack works with the compositor → **precedent exists for both:** Sailfish OS (Lipstick) and AsteroidOS run Qt Wayland compositors on libhybris via `qt5-qpa-hwcomposer-plugin`; Lomiri runs Mir on libhybris. Confirm on the 6a in Stage 5a.
