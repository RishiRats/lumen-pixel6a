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
- Phoc + Phosh running as the shell. **No longer temporary:** DECISIONS 068 makes Phosh the
  permanent UI, as NetHunter Pro ships it.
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

## Stage 5 — Custom tile-UI shell — ❌ RETIRED 2026-11-03 (DECISIONS 068)
*Superseded by Stage 7. The shell was built and did run as the phone's session
(5a-5c plus most of 5d/5e landed; see DECISIONS 030-033, 060, 061), but the
project pivoted to NetHunter Pro and Phosh replaces it. The code stays in
`shell/` and in git history. The plan below is kept as the record of what was
built, and as the starting point if the tile UI is ever revived.*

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

## Stage 7 — NetHunter Pro for bluejay (current)
> **Reshaped 2026-11-04 by DECISIONS 070:** Kali cannot be the base system (libhybris is pinned to
> glibc 2.41, every Kali branch ships 2.43). Kali's userland runs in a chroot instead, and 7b/7c
> below no longer apply as written -- there is no new base image to boot. Phosh remains wanted but
> phoc stalls before creating its Wayland socket; the tile shell is still the working session.
Kali rolling + Phosh + the NetHunter tool set on our existing boot chain
(DECISIONS 068; pipeline and ABI notes in `rootfs/nethunter/README.md`).
There is no upstream image for the 6a -- NetHunter Pro is a mainline-Linux
distro -- so we reuse upstream's device-independent rootfs variant and graft
the hybris layer on.

**7a — Build the image**
- `scripts/make-nethunter-rootfs.sh`: upstream Kali arm64 rootfs -> hybris
  graft -> flashable `rootfs.img`. Stages 1 and 2 need `/dev/kvm`.
- Settle the two ABI conflicts at apt-solve time: PulseAudio 17.0 (Kali) vs
  14.2 (Droidian, `module-droid` is ABI-locked), and oFono 2.19 vs 1.29
  (binder plugin ABI). First attempt takes both stacks from Droidian; fallback
  is forward-porting DECISIONS 048/049.

**7b — Boot it**
- Flash as userdata (`scripts/make-userdata.sh`), keep
  `~/lumen-work/userdata/userdata-sparse.img` as the way back to Lumen.
- Phosh reaches the display; touch, keyboard, lock screen.

**7c — Re-verify the hardware we already had**
- Audio (speaker, mic), calls on the owner's SIM, Bluetooth, Wi-Fi, sensors.
  Everything in DECISIONS 046-061 has to be re-proven on the new userland.

**7d — Make it an actual pentest phone**
- The 6a's `bcmdhd4389` advertises monitor mode but does not deliver it: a
  `mon0` interface comes up as `type managed`, tcpdump sees Ethernet framing
  rather than radiotap, and it captures 0 packets (measured, DECISIONS 071).
  FullMAC firmware, no raw-frame path. So: USB-C OTG host mode plus
  `rtl88xxau`-class drivers in our kernel, and an external adapter. This, not
  the distro swap, is what makes the tooling useful.

**Exit:** phone boots NetHunter Pro, makes a call, and runs the Kali tooling
against an external Wi-Fi adapter in monitor mode.

---

## Time expectations
Solo developer with a full-time job: stages 1–2 likely take weeks to a couple of months of evenings and weekends. Stage 5 (full custom shell) was the biggest job and is now retired; Stage 7's cost is concentrated in re-proving audio and telephony against Kali's library versions, and in the kernel work for an external Wi-Fi adapter. Treat estimates loosely and update this file with actuals.

## External constraint
Google security updates for the 6a are believed to end around mid-2027 (verify). After that the vendor kernel won't receive upstream security patches; plan the security story around this date.
