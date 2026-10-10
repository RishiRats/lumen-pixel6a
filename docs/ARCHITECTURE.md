# Architecture

## Overview

```
┌────────────────────────────────────────────────────────┐
│  Apps: Flatpak (GTK4/Kirigami) · Web apps · Matrix     │
├────────────────────────────────────────────────────────┤
│  Custom tile-UI shell (Qt/QML) = Wayland compositor    │
│  start screen · app list · lock screen · action center │
│  notifications · on-screen keyboard · transitions      │
├────────────────────────────────────────────────────────┤
│  System services: ModemManager, NetworkManager, UPower,│
│  feedbackd, iio-sensor-proxy, PipeWire, BlueZ          │
├────────────────────────────────────────────────────────┤
│  Debian userland (glibc, systemd) · OSTree read-only   │
├──────────────────────────┬─────────────────────────────┤
│  libhybris bridge  ◄─────┤  Halium container           │
│                          │  (minimal Android: vendor   │
│                          │   HALs, hwcomposer, radio)  │
├──────────────────────────┴─────────────────────────────┤
│  Pixel 6a Android vendor kernel (downstream, gs101)    │
└────────────────────────────────────────────────────────┘
```

## Layers

### Kernel
- The Pixel 6a downstream kernel (Google's `gs101` / `bluejay` sources).
- Changes are kept as **defconfig fragments + a patch series** in `kernel/`, never a diverged tree.
- Halium needs certain options enabled (namespaces, cgroups, and others listed in Halium's kernel requirements). Apply KSPP hardening options where they don't break vendor drivers.
- Prior experience: maintainer has built and upstreamed a NetHunter kernel for this device.

### Halium + libhybris
- Vendor drivers (GPU, modem, audio, camera, sensors) are closed and built for Android's Bionic libc.
- Halium runs a **minimal Android container** with only the services needed to drive hardware (servicemanager, hwcomposer, gralloc, audio/radio/sensor HALs). No launcher, apps, or Google services.
- libhybris lets the glibc userland load Bionic-built vendor libraries.
- Expected runtime overhead: roughly 100–200 MB RAM (estimate — measure on device with `free -m` / `top`).
- **Why not mainline:** a solo mainline port of Tensor would mean writing/porting display, GPU, power, USB, etc.; modem and camera are effectively out of reach. Vendor kernel also has Google's tuned power management, so battery is likely better on Halium early on.

### Base system
- Debian, built using Droidian's tooling and device-port template.
- systemd, glibc.
- **OSTree** for an immutable, read-only root with atomic updates and rollback.

### Shell (custom, also the compositor)
- A **full custom Qt/QML shell** that is also the Wayland compositor. It has to be the compositor because tile-UI transitions (turnstile, tilt, app open/close animations) animate *app windows*, not just the home screen.
- **Base (decide by spike, DECISIONS 008):**
  - **Qt Wayland Compositor (preferred starting point):** shell and compositor in one QML codebase; simplest path to window animations; runs nested on the laptop.
  - **Mir + QML (alternative):** the approach Lomiri (Ubuntu Touch) uses; more proven on phones and on libhybris, but heavier and a bigger dependency.
- **Responsibilities the shell takes over from Phosh:** start screen, app list, app switcher, lock screen (PAM authentication), notification server (freedesktop D-Bus), action center / quick settings, status bar, on-screen keyboard integration, rotation, screen blanking, power menu.
- **What we still reuse underneath:** ModemManager (modem), NetworkManager, UPower (battery), feedbackd (vibration/LEDs/sounds), iio-sensor-proxy (rotation/light), PipeWire (audio), BlueZ, logind/PAM. Calls and SMS remain GNOME Calls / Chats — they're normal Wayland apps.
- **Bring-up:** Stage 2 uses stock Phoc + Phosh purely to validate hardware, so hardware problems and shell problems are never debugged at the same time.
- **Lomiri as reference:** Lomiri is an existing open-source QML phone shell. Study it (and reuse GPL-compatible components where licensing allows) before writing hard parts like the greeter or indicators.

### Shell design language ("tile UI")
Inspired by the Windows Phone / Lumia design language. Use the language, not Microsoft's assets (see CLAUDE.md rules).

- **Start screen:** vertically scrolling grid of square/rectangular tiles in three sizes (small 1×1, medium 2×2, wide 4×2). Tiles are pinnable, resizable, reorderable. Flat accent colours; optional wallpaper showing through tiles.
- **App list:** swipe left from start → alphabetical list with letter-jump grid; long-press to pin. Built from installed `.desktop` files.
- **Tile icons:** the app's freedesktop `-symbolic` icon painted white on the accent colour; full-colour icon as fallback.
- **Navigation:** Android-style gestures, no on-screen buttons: swipe up = home, swipe up and hold = recents (horizontal cards, flick up to close), edge swipe = back (Alt+Left to the app). App windows are always maximized and drawn without close/minimize/maximize buttons.
- **Typography:** large, light-weight lowercase headings; content-first, minimal chrome. Font: **Selawik** (OFL).
- **Layouts:** "pivot" (swipeable tabs with large headers) and "panorama" (wide horizontally scrolling page) as reusable QML components.
- **Motion:** tilt on press, turnstile page transitions, tile flip/peek animations, continuum transitions. Motion is a core feature — budget time for it.
- **Lock screen:** large clock and date, per-app notification icons with counts, detailed status from one chosen app.
- **Action center:** swipe down from top — quick-setting toggles + notification list.
- **Accent colour:** one system accent applied across tiles, highlights and (where supported) apps.
- **Performance target:** flat visuals keep GPU load low — the UI should stay smooth at the panel's refresh rate on the 6a.

### Live tiles
Third-party apps won't publish tile content, so tiles are fed by the OS:
| Source | Tile content |
|---|---|
| System | Clock, calendar (next event), weather, battery, storage |
| freedesktop notifications | Any app's tile shows its latest notification + unread count — works for every app with no developer support |
| Matrix bridges | Unread counts per network (WhatsApp, Instagram, Discord…) |
| Own apps | Full live content via a small local D-Bus tile API (e.g. TFI bus app next departures) |

### App look and feel
- GTK4/libadwaita and Kirigami apps run fine under the custom compositor, but **won't look tile-UI native**. Apply the system accent colour where toolkits support it; accept some visual inconsistency.
- Own apps (and future default apps) can use the shared QML tile-UI component library from `shell/` for a consistent look.

### Apps
- **Native:** Flathub through GNOME Software, filtered/curated for mobile-friendly apps (LinuxPhoneApps.org is a reference list). Defaults to bundle: Calls, Chats (SMS), Maps, Web, Contacts, Clocks, Camera, Fractal (Matrix), Flare (Signal), Tuba (Mastodon), Authenticator (TOTP).
- **Web apps:** GNOME Web installs sites as standalone apps, each with an isolated profile. Chromium can be offered for PWAs that need fuller support.
- **Notifications:** UnifiedPush with a user-chosen push server (e.g. ntfy). Only apps that support UnifiedPush benefit.
- **Messaging:** self-hosted Matrix server + mautrix bridges (WhatsApp, Meta/Instagram/Messenger, Discord, Telegram, Signal) → one Matrix client as the default messaging app. Teams is not bridged (poor support + work-account policy concerns); use it as a web app.
- **Own apps:** small apps that fill local gaps, e.g. a TFI real-time bus app using NTA GTFS-Realtime open data.
- **Android apps:** not in the default image. See DECISIONS.md.

## Known limitations (by design)

| Missing | Why |
|---|---|
| Tap to pay | Requires Visa/Mastercard token-requestor certification and issuer agreements. Not achievable for this project. |
| Google Wallet, many banking apps | Play Integrity attestation — fails on any non-certified device, including inside Waydroid. |
| WhatsApp as a primary account | WhatsApp Web / bridges are linked devices; a primary phone registration is still needed. |
| Titan M2 hardware-backed keys | Not usable from a Linux userland without major work; disk encryption is weaker against physical attacks than stock Android. |
| Reliable push for non-UnifiedPush apps | No Google FCM; web push needs a running browser. |
