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

A phone-shaped window opens. Tap a tile and the tiles turnstile out, then the app opens maximized.
`←` closes the app and `○` returns to start (the app keeps running behind).

You can also point any app at it by hand: `WAYLAND_DISPLAY=lumen-0 GDK_BACKEND=wayland gnome-calculator`.
GNOME apps are D-Bus single-instance, so if a copy is already running on your desktop, launch through
`dbus-run-session --` (the tiles do this for you).

`LUMEN_SPIKE_SHOT=/tmp/shot.png` saves a screenshot 3 s after startup and 3 s after an app opens.

## Findings so far

- GTK4 apps render through the GPU on the laptop once the compositor offers `linux-dmabuf`
  (`QT_WAYLAND_HARDWARE_INTEGRATION`, set in `main.cpp`). Without it, GTK's Vulkan renderer fails
  with `VK_ERROR_SURFACE_LOST_KHR`.
- GTK sends `unset_maximized` at startup, and Qt's default handling undoes a maximize the compositor
  just sent. A phone shell has to enforce "always maximized" itself (see `Connections` in `Main.qml`).
- About 250 lines of QML/C++ gave us a start screen, a live clock tile, app launch, turnstile in/out,
  and back/start buttons. That's the "simplest path to window animations" claim in DECISIONS 008
  holding up.

## Not tested yet

- The libhybris/hwcomposer GPU path (Qt 6 needs a hwcomposer QPA plugin; Sailfish's is Qt 5).
- Touch input, the on-screen keyboard (text-input-v3 / input-method), and multiple windows or popups per app.
- Mir comparison.
