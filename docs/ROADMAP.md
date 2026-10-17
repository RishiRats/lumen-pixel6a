# Roadmap

Each stage ends in something that works on the device. Don't start a stage until the previous one's exit criteria are met. Each stage is also a planned video for the RishiRats YouTube channel — keep notes, logs and photos as you go.

---

## Stage 0 — Validate the idea (no OS work) — ✅ done 2026-10-10
- Spend one week on the current phone using only web apps and Linux-available alternatives for daily apps.
- List the top 10 daily apps and classify each: **native exists / web works / Matrix bridge / no realistic option**.
- Resolve the open questions in `CLAUDE.md` §7.
- **Shell spike (on the Fedora laptop, nested):** build a throwaway prototype with Qt Wayland Compositor — a start screen with a few tiles, launching one real app (e.g. a terminal) with a turnstile animation. If time allows, try the same idea with Mir. Pick the base and record it in DECISIONS 008.

**Exit:** gap list written (waived by DECISIONS 011); open questions answered in `DECISIONS.md`; shell base chosen.

## Stage 1 — Boot to a shell
Step-by-step runbook: `docs/BRINGUP.md`.
- Back up device-unique partitions (`persist`, `efs`, `modem` and related) to the build host. **Do this before any flashing.**
- Set up the build container on the Fedora host.
- Build the bluejay kernel with Halium-required configs.
- Build a Halium system image and a minimal Debian rootfs using Droidian tooling.
- Test with `fastboot boot` before flashing.

**Exit:** device boots; SSH over USB (RNDIS) works; `dmesg` and Halium container logs collected.
— **met 2026-10-15** (`ssh droidian@10.15.19.82`, Droidian 101 on our 6.1.145 kernel). Two fixes
got us there: multi-pass vendor-module loading in the initrd, and placing the Android GSI next to
`rootfs.img` on userdata. See `milestone.txt` and `docs/debug-log.md`. The Android container
(`lxc@android`) still fails — that is Stage 2's first job.

## Stage 2 — A usable phone
- Phoc + stock Phosh running **as a temporary bring-up shell** (validates hardware independently of our shell).
- Display, touch, brightness, rotation.
- Wi-Fi, mobile data, calls, SMS, audio (speaker, earpiece, mic).
- Suspend/resume and battery reporting.

**Where this actually stands (2026-10-17).** Display, touch, brightness, Wi-Fi and battery
reporting work; the shell is the session and survives a reboot. Still open, worst first:
1. **Modem** — `modem_state` is `OFFLINE` and nothing boots it; see DECISIONS 043 for the four
   things missing. Until this moves, calls, SMS and mobile data are all blocked.
2. **Audio** — the HAL loads but `adev_open` returns EINVAL (the AoC service is not serving).
   Needed for a call as much as for music.
3. **Sensors** — the bridge fails `request_sensor`, so there is no rotation.
4. **Bluetooth** — the kernel needs `CONFIG_BT_HCIVHCI`; no adapter exists without it.
5. **Suspend/resume** — never verified.

**Exit:** can make a call, send an SMS, browse on Wi-Fi and mobile data; phone survives overnight suspend.

## Stage 3 — Security baseline
- LUKS encryption for user data.
- AppArmor profiles for system services.
- nftables default-deny inbound.
- hardened_malloc integrated.
- KSPP kernel options that don't break drivers.
- OSTree immutable root with working update + rollback.
- First full version of the threat model in `SECURITY.md`.

**Exit:** controls in `SECURITY.md` are implemented and tested; an update and a rollback both succeed on device.

## Stage 4 — App layer
- Flathub with curated mobile app list; defaults bundled.
- Web-app install flow with isolated profiles.
- UnifiedPush with a push server.
- Matrix server + bridges (self-hosted), one default Matrix client.
- Measure notification reliability and battery impact.

**Exit:** daily-app gap list from Stage 0 re-checked; messaging works across bridged networks with notifications.

## Stage 5 — Custom tile-UI shell
The largest stage in the project. Develop nested on the laptop first; move to the phone at each milestone. Each sub-stage is shippable.

**5a — Compositor core**
- Shell runs as the compositor on the phone: launches apps, switches, closes, handles rotation and screen blanking.
- GPU path confirmed working on libhybris.
- Basic status bar.

**5b — Start screen and app list**
- Tile grid with small/medium/wide tiles; pin, resize, reorder; persists across reboots.
- Alphabetical app list with letter-jump.
- Accent colour setting; Selawik font.

**5c — Core system UI** (replaces Phosh completely after this)
- Lock screen with PAM authentication (PIN/password).
- Notification server (freedesktop D-Bus) + action center with quick toggles (Wi-Fi, data, Bluetooth, flashlight, rotation lock, brightness).
- On-screen keyboard integrated.
- Incoming call handling works with GNOME Calls while locked.
- Power menu, volume/brightness overlays.

**5d — Live tiles**
- System tiles (clock, calendar, weather, battery).
- Notification-driven tiles for every app.
- Matrix unread-count tiles.
- Local D-Bus tile API for own apps.

**5e — Motion and polish**
- Tilt, turnstile, tile flips, continuum transitions.
- Pivot and panorama QML components.
- Settings app styled in tile UI.
- Apply the Lumen name and branding (logo, boot splash, first-boot screen).

**Exit:** Phosh removed from the image; first-boot experience is the tile UI end to end. Budget the most time here — this is where solo projects usually stall.

## Stage 6 — Stretch goals (pick any)
- Verified boot with a custom AVB key + dm-verity, then relock the bootloader (follow device-safety rules in `CLAUDE.md`).
- NFC security toolkit (tag analysis, reading what data own cards expose) — only if the NFC HAL works through Halium.
- Own apps (e.g. TFI real-time bus app).
- Optional Android compatibility (off by default) — only after a recorded decision.
- Mainline experiments on individual subsystems (display, USB) as side projects.

---

## Time expectations
Solo developer with a full-time job: stages 1–2 likely take weeks to a couple of months of evenings and weekends. Stage 5 (full custom shell) is the biggest job in the project — expect it to take longer than all kernel/Halium work combined. Stages 3–4 can run in parallel with Stage 5 since the shell is developed nested on the laptop. Treat estimates loosely and update this file with actuals.

## External constraint
Google security updates for the 6a are believed to end around mid-2027 (verify). After that the vendor kernel won't receive upstream security patches; plan the security story around this date.
