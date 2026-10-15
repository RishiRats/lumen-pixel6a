# Shell spike: Qt Wayland Compositor (throwaway)

A throwaway Stage 0 prototype for DECISIONS 008. It tests whether a Qt/QML shell that is also the
Wayland compositor is a good base for the tile UI. **Not production code.** Delete it once the
decision is recorded.

## Build & run (Fedora, nested inside your desktop session)

```bash
sudo dnf install -y cmake qt6-qtwayland-devel qt6-qtdeclarative-devel qt6-qtbase-devel
cmake -S . -B build && cmake --build build -j"$(nproc)"
./build/lumen-shell-spike
```

A phone-shaped window opens. Drag with the mouse to use the gestures:

| Gesture | Action |
|---|---|
| Swipe up from bottom edge | Home (start screen) |
| Swipe up from bottom edge and hold | Recents: swipe cards sideways, tap to switch, flick a card up to close the app |
| Swipe in from left or right edge | Back (sends Alt+Left to the app) |
| Swipe left on start, or tap → | App list. Tap a letter for the jump grid. Long-press an app to pin it |
| Long-press a tile | Edit: ✕ unpins, ⤡ cycles medium → small → wide |

Tiles and the app list come from the installed `.desktop` files, so every installed app (including
Flatpaks) shows up with its icon. Pinned tiles persist in `~/.config/Lumen/shell-spike.conf`.

The shell starts its own private D-Bus session bus, and every app it launches joins that bus. GNOME
apps are D-Bus single-instance, so on your desktop's bus they'd open in the desktop's copy instead.

Dev aids: `LUMEN_SPIKE_SHOT=/tmp/shot.png` saves a screenshot 3 s after startup and 3 s after an app
opens. `LUMEN_SPIKE_PAGE=1` starts on the app list. `LUMEN_SPIKE_LAUNCH=org.gnome.Calculator,...`
launches apps through the tap path and logs tap-to-visible times (add `QT_FORCE_STDERR_LOGGING=1`:
Fedora's Qt otherwise logs to the journal).

## Findings so far

- GTK4 apps render through the GPU on the laptop once the compositor offers `linux-dmabuf`
  (`QT_WAYLAND_HARDWARE_INTEGRATION`, set in `main.cpp`). Without it, GTK's Vulkan renderer fails
  with `VK_ERROR_SURFACE_LOST_KHR`.
- GTK sends `unset_maximized` at startup, and Qt's default handling undoes a maximize the compositor
  just sent. A phone shell has to enforce "always maximized" itself (see `Connections` in `Main.qml`).
- GTK window buttons are removed by setting `button-layout ':'` in GSettings. The spike keeps this in
  a private keyfile so it doesn't touch your desktop. The real image sets it as a system default,
  along with `color-scheme 'prefer-dark'`.
- Tiles use the app's `-symbolic` icon painted white. QtSvg can't render icons that use SVG
  masks/filters (Snapshot, Decibels), so those fall back to the full-colour icon.
- 18 of the GNOME apps on the laptop declare `X-Purism-FormFactor=Mobile` (Calculator, Clocks,
  Weather, Files, Settings, Software, Camera, Maps, Contacts, Calendar...). These are the apps
  Phosh/postmarketOS ship; at phone width they switch to their mobile layout.
- **Launch latency** (laptop): about 0.5–0.75 s from tap to the app's first full-screen frame, which
  is GTK's own startup time (the same as on GNOME). Two things made it worse and are fixed. A new
  `dbus-run-session` per app cost +0.4 s each and about 2.6 s when cold; the shell now runs one
  session bus and warms the settings portal at startup. The shell also used to wait 400 ms for the
  tiles to finish animating before starting the app; it now starts the app straight away. A launch
  within about 2.5 s of the shell starting still takes about 2.3 s, while session services finish
  starting. That doesn't matter on a phone, where the shell starts at boot.
- A WP-style **splash** (app icon on the accent colour) turnstiles in straight away, so a tap always
  responds instantly. The app replaces it once it has drawn.
- **"App opens from the corner" glitch:** GTK restores its saved non-maximized state at startup, so
  its first frame was its desktop-size window in the top-left corner. The shell now reveals an app
  only once a frame fills the screen, with a 700 ms fallback for fixed-size apps.
- About 250 lines of QML/C++ gave us a start screen, a live clock tile, app launch, turnstile in/out,
  and back/start buttons. That's the "simplest path to window animations" claim in DECISIONS 008
  holding up.

## On the phone (as of 2026-10-15)

The shell runs as the phone's session: `lumen-shell.service`, installed by
`scripts/install-shell-service.sh`, binary at `/opt/lumen-shell`, and the phone boots into it from
the power button. phosh is masked -- two compositors fight over DRM master.

Dev loop on device: edit here, `scp` to `/home/droidian/lumen-shell/`, `cmake --build build -j8`,
`install -m755 build/lumen-shell-spike /opt/lumen-shell/`, `systemctl restart lumen-shell`, and read
it with `journalctl -u lumen-shell -f`. `run-shell.sh` still works for a manual run (logs to
`/tmp/shell.log`); stop the service first.

Working on device: display, touch in apps, app launch (~400 ms), phone app layouts, notification
banner + panel, status bar clear of the hole-punch camera, our own keyboard, PAM lock screen, power
key. Not working: Firefox takes neither touch nor keyboard, Settings waits ~25 s on a ModemManager
D-Bus activation, pulseaudio crash-loops, many app icons fail to load, GPU is llvmpipe, and apps are
not resized when the keyboard covers them. See `docs/DECISIONS.md` 030-033.

## Not tested yet

- The libhybris/hwcomposer GPU path (Qt 6 needs a hwcomposer QPA plugin; Sailfish's is Qt 5).
- Back gesture behaviour per app: Alt+Left works in libadwaita navigation views and browsers, but
  apps with no back concept ignore it, and there's no "back at root closes the app" yet.
- Multiple windows per app. (Touch, popups and the on-screen keyboard are done -- DECISIONS 031-032.)
- Mir comparison.
