# Lumen

**A real Linux phone OS on the Google Pixel 6a.** It boots to its own shell in
about 40 seconds, plays audio through the speaker, hears you through the mic,
talks to Bluetooth devices, and — on a real SIM — registers on LTE and makes and
receives calls with good audio in both directions.

> ### This is an experiment, not a daily driver
>
> It is published because the findings are useful, not because you should put it
> on your only phone. There is **no camera**, **no mobile data**, **no SMS**, no
> sensors or auto-rotate, and the GPU is unused so everything renders in
> software at 17–30 fps. Telephony works but `ofonod` crashes and comes back
> without the SIM until you re-seat it.
>
> If you want a working pentest phone on a Pixel 6a today, use
> [bluejay-kali_nethunter](https://github.com/RishiRats/bluejay-kali_nethunter)
> instead. Lumen is for people who want to see how far a Halium/libhybris port
> can be pushed on a Tensor device, and what it costs.

Device: Pixel 6a (`bluejay`, Google Tensor `gs101`). Base: Droidian/Debian with
the vendor blobs running in an Android container via Halium + libhybris.

---

## Screenshots

The shell is original — not Phosh, not Lomiri. Qt Wayland compositor, three
themes from one token set, everything sized for one hand.

| Lock | Home | App rail |
|---|---|---|
| ![Lock screen](docs/lumen-shell-handoff/screenshots/night/01-lock.png) | ![Home](docs/lumen-shell-handoff/screenshots/night/03-home.png) | ![App rail](docs/lumen-shell-handoff/screenshots/night/04-home-rail-peek.png) |

| PIN entry | Volume OSD | Notifications |
|---|---|---|
| ![PIN](docs/lumen-shell-handoff/screenshots/night/02-lock-pin.png) | ![Volume](docs/lumen-shell-handoff/screenshots/night/05-home-volume-osd.png) | ![Notifications](docs/lumen-shell-handoff/screenshots/night/10-notifications.png) |

| Launcher | Running apps | Files |
|---|---|---|
| ![Launcher](docs/lumen-shell-handoff/screenshots/night/06-launcher-apps.png) | ![Running](docs/lumen-shell-handoff/screenshots/night/07-launcher-run.png) | ![Files](docs/lumen-shell-handoff/screenshots/night/08-launcher-files.png) |

**Control panel** — brightness, volume, radios, theme picker, and a Modem tile
that restarts the RIL when ofono falls over:

![Control panel](docs/lumen-shell-handoff/screenshots/night/09-control-panel.png)

### Three themes

| Night (default) | Day | Rose |
|---|---|---|
| ![Night](docs/lumen-shell-handoff/screenshots/night/03-home.png) | ![Day](docs/lumen-shell-handoff/screenshots/day/03-home.png) | ![Rose](docs/lumen-shell-handoff/screenshots/rose/03-home.png) |

Full set for every theme in [`docs/lumen-shell-handoff/screenshots/`](docs/lumen-shell-handoff/screenshots/),
with the design tokens that generate them in
[`docs/lumen-shell-handoff/design-system/`](docs/lumen-shell-handoff/).

---

## What works

| | Notes |
|---|---|
| **Boots unattended** | To `lumen-shell`, ~40 s, no laptop attached |
| **Display, touch, brightness** | |
| **Wi-Fi** | |
| **Bluetooth** | `hci0` on the phone's own address, scans real devices (DECISIONS 053) |
| **Audio — speaker and mic** | Both directions, with volume control (DECISIONS 046–051) |
| **Telephony — calls** | Registered on LTE, full SIM read, calls in and out with good audio both ways (DECISIONS 055–059) |
| **Battery reporting** | |
| **The shell** | Status bar that avoids the hole-punch, three themes, wallpaper from Settings, PAM lock screen, on-screen keyboard, A–Z app rail, notifications, double-tap to sleep/wake, power menu, Recents |
| **Android container** | LXC container with the vendor HALs, apex binds, radios autostarted after boot |
| **Kali chroot** | `/userdata/kali-rootfs`, entered with `lumen-kali` (DECISIONS 070) |
| **Runs real apps** | GNOME Settings, Text Editor, Firefox, in phone layouts |

## What does not work

| | Why |
|---|---|
| **Camera** | Never attempted. No camera HAL work exists in this project at all. |
| **Mobile data** | `ConnectionManager` returns `NotImplemented` |
| **SMS** | Never worked |
| **Sensors / auto-rotate** | `sensorfw` needs an AIDL backend; still to do (DECISIONS 052) |
| **GPU** | Unused. Everything renders through llvmpipe at 30+ ms/frame → 17–30 fps under interaction. The GPU is powered off (DECISIONS 067, open) |
| **ofono stability** | SEGVs inside libgbinder's radio plugin and restarts without the SIM. Re-seating the SIM is the only reliable cure |
| **Suspend / resume** | Never verified |
| **NFC** | Untested through Halium |
| **Tap to pay** | Structurally impossible — needs Visa/Mastercard token-requestor certification |
| **Phosh** | `phoc` initialises DRM on `card0` and stalls before creating the Wayland socket |

---

## The pattern that explains most of this project

Four subsystems looked impossible and all four had the same shape: **Droidian's
HAL clients are from the HIDL era, and the Pixel 6a's vendor image is Android 16,
which is AIDL-only.** Every fix was to build a newer upstream client, not to
write anything new:

| Subsystem | Fix | Decision |
|---|---|---|
| Audio | `pulseaudio-modules-droid`, patched for `PCM_FLOAT` | 048–051 |
| Bluetooth | `bluebinder` (upstream has an AIDL path) + `libgbinder` 1.1.54 | 053 |
| Radio | `ofono-binder-plugin` 1.1.33 + `libgbinder-radio` 1.6.6 | 058 |
| Sensors | `sensorfw` with the AIDL backend — **still to do** | 052 |

If something here looks like a wall, check the HAL generation first. Also check
`/etc/gbinder.d`: Droidian sets `ApiLevel=33` while this image is 36, which
silently breaks every AIDL lookup until corrected.

A second recurring lesson: several things blamed on the "locked-down secure
side" turned out to be our own bugs. Trusty IPC, GSA and the AoC were blocked by
**module load order** — `trusty-ipc.ko` must load before `trusty-virtio.ko` or
the TEE refuses the virtio descriptor (DECISIONS 046). No custom AVB key and no
relocked bootloader were needed.

---

## Architecture

| Layer | Choice |
|---|---|
| Kernel | Pixel 6a downstream Android kernel + Halium configs, built from LineageOS source |
| Hardware bridge | Halium + libhybris; vendor blobs run in a minimal Android container |
| Base system | Droidian/Debian (it carries the glibc 2.41 that libhybris is pinned to) |
| Session | `lumen-shell`, a Qt Wayland compositor |
| Pentest tooling | Kali in a chroot at `/userdata/kali-rootfs` |

Root is a **loop file on a writable `/userdata`**, not a flashed partition. That
is deliberate: a new image can be assembled on the phone beside the running one
and selected by renaming, so the working install is always the rollback.

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

---

## Building

Scripts are in [`scripts/`](scripts/) and expect a Linux host with `fastboot`,
`adb` and a container runtime.

```bash
scripts/kernel-sync.sh        # fetch LineageOS kernel source (pinned manifest)
scripts/kernel-build.sh       # build the Lumen kernel (Kleaf/Bazel)
scripts/make-initrd.sh        # Halium initrd
scripts/kernel-bootimg.sh     # pack boot.img, stamped with stock's patch level
scripts/make-rootfs.sh        # Droidian rootfs + our overlays
scripts/make-userdata.sh      # the userdata image holding rootfs.img
```

**Always stamp `boot.img` with the stock security-patch level** — `kernel-bootimg.sh`
does this. Without it, KeyMint locks `userdata`.

## Installing

> Read [`docs/BRINGUP.md`](docs/BRINGUP.md) fully first. This wipes the phone and
> requires an unlocked bootloader.

1. **Back up the device-unique partitions first.** `scripts/backup-device-partitions.sh`.
   `persist`, `efs` and `modem` hold IMEI and radio calibration and cannot be
   downloaded again. Keep the backup private — it contains your IMEI.
2. Unlock the bootloader (wipes the phone).
3. Flash the Lumen `boot.img` to `boot_a` and write the userdata image.
4. First boot comes up on USB networking: `ssh droidian@10.15.19.82`.

**There is no Android recovery while the Lumen boot image is flashed** —
recovery lives inside `boot` on the 6a. Recovery means the bootloader
(Vol-Down + Power) and reflashing a stock boot image.

Never flash a bootloader older than the device's current one. The 6a has an
anti-rollback counter and flashing below it can hard-brick the phone.

---

## NetHunter Pro: what happened

The project pivoted to NetHunter Pro (Kali + Phosh) in November 2026 and hit a
hard wall, which is worth recording so nobody repeats it:

**Kali cannot be the base system.** Droidian's `libhybris-common1` declares
`libc6 (>> 2.41), libc6 (<< 2.42)` — a hand-written exact pin, because libhybris
reads glibc's private pthread TLS layout. Every Kali branch ships glibc **2.43**;
this phone has 2.41-12. A Kali base means porting libhybris's TLS shim, risking
the GPU, HALs, audio and modem together.

So Droidian stayed the base and **Kali runs in a chroot** (DECISIONS 070). The
rootfs build (Kali rolling + `kali-linux-core` + `nethunter`, 933 MB) succeeded;
the hybris graft was abandoned; **Phosh never worked**. NetHunter Pro as an
operating system never ran on this device.

---

## Repo layout

| Path | What |
|---|---|
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | **The valuable part.** Every decision with its evidence, including the dead ends |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | The stack, layer by layer |
| [`docs/BRINGUP.md`](docs/BRINGUP.md) | Step-by-step bring-up runbook |
| [`docs/ROADMAP.md`](docs/ROADMAP.md) | Stages, what is done and what is not |
| [`docs/SECURITY.md`](docs/SECURITY.md) | Threat model and boot chain |
| [`docs/lumen-shell-handoff/`](docs/lumen-shell-handoff/) | Shell design system, tokens, screenshots, build brief |
| [`scripts/`](scripts/) | Build, flash, backup and on-device helpers |
| [`shell/`](shell/) | The Lumen shell |
| [`rootfs/`](rootfs/) | Rootfs recipes and patches |
| [`kernel/`](kernel/) | Kernel config and module notes |
| `HANDOFF.txt`, `milestone.txt` | Working notes, written as the work happened |

---

## Credits

Built on [Halium](https://halium.org/), [libhybris](https://github.com/libhybris/libhybris),
[Droidian](https://droidian.org/), [LineageOS](https://lineageos.org/) kernel
source, and [Kali NetHunter](https://www.kali.org/docs/nethunter/).

LuneOS's bluejay Halium 16 kernel/boot port was the one existing piece of prior
art for this SoC and saved considerable time.

## Authors

- **RishiRats** — [LinkedIn](https://www.linkedin.com/in/rishi-raturi/)
- **Claude** (Anthropic)
