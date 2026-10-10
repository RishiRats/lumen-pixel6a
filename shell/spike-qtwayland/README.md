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

You can also point any app at it by hand: `WAYLAND_DISPLAY=lumen-0 GDK_BACKEND=wayland gnome-calculator`.
GNOME apps are D-Bus single-instance, so if a copy is already running on your desktop, launch through
`dbus-run-session --` (the tiles do this for you).

Dev aids: `LUMEN_SPIKE_SHOT=/tmp/shot.png` saves a screenshot 3 s after startup and 3 s after an app
opens. `LUMEN_SPIKE_PAGE=1` starts on the app list.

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
- About 250 lines of QML/C++ gave us a start screen, a live clock tile, app launch, turnstile in/out,
  and back/start buttons. That's the "simplest path to window animations" claim in DECISIONS 008
  holding up.

## Not tested yet

- The libhybris/hwcomposer GPU path (Qt 6 needs a hwcomposer QPA plugin; Sailfish's is Qt 5).
- Back gesture behaviour per app: Alt+Left works in libadwaita navigation views and browsers, but
  apps with no back concept ignore it, and there's no "back at root closes the app" yet.
- Touch input, the on-screen keyboard (text-input-v3 / input-method), and multiple windows or popups per app.
- Mir comparison.
