# Lumen Shell

The phone shell of Lumen OS, implementing `docs/lumen-shell-handoff/`. It is a
Qt 6 Wayland **compositor**, not a layer-shell client: the status bar, gesture
strip, panels and lock screen are items in this process.

## Why not Phoc + GTK4 (the brief's suggestion)

Measured on this device:

- Phoc on the hwcomposer/hybris backend cannot render at all: Mali's Android
  EGL does not export `EGL_EXT_image_dma_buf_import` and wlroots' GLES2
  renderer hard-requires it, so the renderer is never created (DECISIONS 026).
- Phoc via DRM + pixman does run (phosh reached its lock screen here) but is
  software-rendered too, so it buys nothing over Qt -- and wlroots' gamma LUT
  is what corrupted colour on this panel (DECISIONS 029).
- As the compositor we do not need `wlr-layer-shell` or `ext-session-lock-v1`:
  the lock screen is drawn by the compositor, which is stronger than a lock
  client that can crash.

## Generated files -- never edit

| File | From | Generator |
| --- | --- | --- |
| `Tokens.qml` | `design-system/tokens.json` | `tools/gen-tokens.py` |
| `Icons.qml` | `design-system/components/bundle.js` | `tools/gen-icons.py` |

"The rice is the tokens": a new look is new token values, never edited
components. Re-run both generators after any handoff update.

## Build and run

    cmake -S . -B build -G Ninja && cmake --build build -j8

On the device it needs the same display setup as any shell here: the DRM pitch
shim (`lumen-drm-shim.c`), atomic KMS, panel self-refresh off while rendering
and the DQE bypass. The shell renders at `QT_SCALE_FACTOR=2.7` (the handoff is
drawn at 400 logical px wide; 1080/2.7 = 400) while clients keep an integer
output scale of 2, because GTK cannot do fractional scales.

Development aids: `LUMEN_THEME=dark|rose|light` picks the theme at startup,
writing one of those words to `/tmp/lumen-theme` switches it live, and
`LUMEN_SPIKE_SHOT_WATCH=1` plus `touch /tmp/lumen-shot-request` writes
`/tmp/lumen-shot.png`.

## Milestones

1. **Scaffold** -- done: tokens + icons pipelines, status bar, gesture strip,
   live theme switch, verified against the handoff in Night, Rose and Day.
2. **Home** -- done: the dusk landscape drawn from the wall-* tokens (sky,
   moon, 16 stars, three ridges) with the shade fade, the clock and date,
   favourites with glyph squares, and the A-Z rail with its peek panel.
3. Launcher: apps, files, run (a hosted terminal client).
4. Control panel. 5. Notifications. 6. OSD. 7. Lock screen. 8. Motion pass.
