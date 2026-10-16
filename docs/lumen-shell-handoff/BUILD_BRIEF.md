# Lumen Shell — build brief

## Goal

Build Lumen Shell as the real phone shell of Lumen OS on a Pixel 6a (codename **bluejay**) running a Halium-based Linux userspace. It must look and behave like `preview/index.html` and `screenshots/`, follow `design-system/README.md`, and take every value from `design-system/tokens.json`.

## Constraints from the project owner

- **Reuse, don't reinvent.** Use existing Linux services and libraries for networking, audio, power, notifications, auth and so on. The shell is a UI over them.
- **Secure by default.** The lock screen never shows notification content. Unlock goes through PAM. The terminal runs as the user, never as root. No telemetry.
- **No Android app layer.** No Waydroid. Apps are native Linux apps plus web apps (installed as `.desktop` entries that open a browser in app mode).
- **Settings come from GNOME Settings / GSettings** where a key already exists (wallpaper, dark/light preference).
- **No blur, no glass.** Solid panels only. That's a deliberate design and performance decision; don't add it back.

## Suggested stack (confirm with the owner before committing)

This is a recommendation, not a decision. Check what already exists in the Lumen OS repo first, and ask if it conflicts.

- **Compositor:** Phoc (the wlroots-based compositor behind Phosh), which already runs on Halium devices with the hwcomposer backend. Alternatively, any wlroots compositor that supports `wlr-layer-shell-unstable-v1` and `ext-session-lock-v1`.
- **Shell client:** GTK 4 + `gtk4-layer-shell`, in Rust (gtk-rs) or C. GTK 4.16+ supports CSS custom properties (`var(--…)`), so `tokens.css` maps almost directly. A QML (Qt Quick + layer-shell-qt) implementation is a reasonable alternative if the owner prefers it; it makes the motion easier.
- **Font:** JetBrains Mono, installed system-wide (packaged on most distros; OFL licence). The shell uses only this font.
- **Scale:** the Pixel 6a is 1080×2400 at roughly 429 ppi. A scale factor of about 2.6–2.75 gives ~400 logical px of width, which is exactly what the design is drawn at (`.lm-phone` is 400×760 logical px). Keep the design's px values as logical px.

## Surfaces (how the screens map to Wayland)

| Surface | How | Notes |
| --- | --- | --- |
| Wallpaper + home (clock, `Favorites`, `AppRail`) | layer-shell, `background` layer, full screen | Apps are normal fullscreen toplevels above it. |
| `StatusBar` | layer-shell, `top` layer, anchored top, exclusive zone = `statusbar-h` (36px) | Display only, no input. |
| Gesture strip | layer-shell, `overlay` layer, anchored bottom, height `gesture-h` (28px), exclusive zone | Takes the touch; split into thirds by x. A swipe up from the left / centre / right third opens control panel / launcher / notifications. |
| `ControlPanel`, `Launcher`, `NotificationPanel` | layer-shell, `overlay`, anchored bottom (+ left / none / right), keyboard interactivity on-demand (exclusive for the launcher) | Follow the finger while the swipe is in progress, then settle (see Motion in the brand book). Swipe down or tap the scrim to close. |
| `Osd`, notification banners | layer-shell, `overlay`, no input except banners | OSD on the right edge near the volume keys; banners rise from the bottom-right. |
| `LockScreen` | `ext-session-lock-v1` | Required for a real lock. If the compositor lacks it, stop and tell the owner rather than faking it with an overlay. |

## What backs each control

| UI | Service / library |
| --- | --- |
| App list (launcher, rail, favourites) | `GAppInfo` / `.desktop` files in the XDG data dirs; web apps are `.desktop` entries too. Favourites are stored in the shell's own GSettings schema. |
| Launcher · Files | `GtkRecentManager` (recently-used.xbel), optionally Tracker/LocalSearch for search. |
| Launcher · Run (terminal) | VTE for GTK 4 (`vte-2.91-gtk4`) running the user's login shell in a pty. Chips = recent commands from shell history, or a configured list. |
| Wi-Fi toggle + list | NetworkManager (libnm / D-Bus) |
| Bluetooth | BlueZ (D-Bus) |
| Power mode | power-profiles-daemon |
| Airplane mode | rfkill (via NetworkManager / `/dev/rfkill`) |
| Night light | GNOME's color/night-light settings if the compositor honours them, otherwise `wlr-gamma-control`; may need a hwcomposer-specific path. |
| Rotate lock | iio-sensor-proxy |
| Volume slider + OSD | PipeWire / WirePlumber |
| Brightness slider + OSD | logind `SetBrightness` on the backlight device (no root), or the sysfs backlight. |
| Battery chip, status bar battery | UPower |
| Screenshot button | `wlr-screencopy` (grim-style) or the compositor's screenshot API |
| Lock / Power off buttons | logind (`Lock`, `PowerOff`) with a confirm step for power off |
| Settings button | launches the settings app (GNOME Settings or Lumen's own) |
| Notifications, banners, DND | The shell implements the `org.freedesktop.Notifications` D-Bus server; DND suppresses banners but keeps the list. |
| Lock · PIN | PAM (a dedicated `lumen-shell` PAM service) |
| Lock · fingerprint | fprintd. On Halium the sensor is behind Android's HAL, so this needs a bridge (Droidian has prior art). Ship PIN-only first. |
| Lock · torch | sysfs LED / feedbackd flashlight |
| Lock · camera | launches the camera app above the lock (limited mode) |
| Wallpaper | see below |
| Theme | see below |

## Theme and wallpaper rules

- **Theme setting:** add a GSettings key in the shell's schema, e.g. `org.lumenos.shell theme` = `night | rose | day`, and switch `data-theme`-equivalent CSS on change. Keep `org.gnome.desktop.interface color-scheme` in sync: Day → `prefer-light`, Night / Rose → `prefer-dark`.
- **Default wallpaper:** the dusk landscape. It must follow the theme. Either redraw it from the `wall-*` tokens (exactly what `Wallpaper` in `bundle.js` does), or ship the three files from `wallpapers/` to `/usr/share/backgrounds/lumen/` and pick by theme. Register them with a `gnome-background-properties` XML so they show up in Settings › Background.
- **Custom wallpaper:** if `org.gnome.desktop.background picture-uri` (or `picture-uri-dark` when dark) points to something other than the Lumen defaults, show that picture instead. Lock screen: `org.gnome.desktop.screensaver picture-uri`, falling back to the home wallpaper.
- Always draw the `shade` fade over any wallpaper (bottom → mid-screen, plus a band under the status bar), as in `.lm-shade`.

## Tokens pipeline

Write a small script that reads `design-system/tokens.json` and generates the shell's theme stylesheets (one per theme, or one file with three scopes). Never copy values by hand. Token names stay the same (`--panel`, `--accent`, `--touch-min`, …) so the brand book's rules can be checked against the code.

## Milestones

1. **Scaffold.** Shell client starts on the device; status bar and gesture strip render with generated tokens; theme switch works.
2. **Home.** Wallpaper (default by theme + custom from GSettings), clock, favourites that launch apps, the A–Z rail with its peek panel.
3. **Launcher.** Apps tab (fuzzy search, most-used first, selected row filled accent), Files tab, Run tab with VTE.
4. **Control panel.** Every toggle, slider and button wired to its service, with real state.
5. **Notifications.** D-Bus server, panel (newest at the bottom), banners, DND, Clear all.
6. **OSD.** Volume and brightness pop-ups on hardware key changes.
7. **Lock screen.** ext-session-lock, PAM PIN, counts-only notifications, torch, camera; fingerprint last.
8. **Motion pass.** Panels follow the finger and settle with the specified easing; reduced-motion fallback.

## Acceptance checks (every milestone)

- Side by side with `screenshots/<theme>/`, the screen matches in layout, spacing, type and colour in **all three themes**.
- Every tap target is at least `touch-min` (48px logical).
- Bottom-up holds: lists and panels anchor to the bottom, empty space is at the top.
- Text contrast meets the brand book's numbers on every surface (it will if only tokens are used).
- Only JetBrains Mono, only the built-in icon style (2px round strokes; port the SVG paths from `ICONS` in `bundle.js`), no emoji, no blur.
- Nothing on the lock screen reveals notification content.
- No idle CPU/GPU use when nothing is animating.
