# Lumen Shell — handoff

Lumen Shell is the phone shell for **Lumen OS**, a lightweight, security-minded Linux OS for the **Google Pixel 6a** built the Halium way. It's a riced, touch-first shell: one mono font, solid panels, rofi-style menus, and every panel comes up from the bottom edge.

This folder is everything needed to build it. The design is finished; the job now is to make it real on the device.

## What's in here

| Path | What it is |
| --- | --- |
| `BUILD_BRIEF.md` | **Read second.** What to build, a suggested stack, which Linux service backs each control, milestones, and acceptance checks. |
| `CLAUDE_CODE_PROMPT.md` | A prompt to paste into Claude Code to start the work. |
| `design-system/README.md` | The brand book: principles, content rules, colour, type, spacing, motion, gestures, layout. **The source of truth for how things look and behave.** |
| `design-system/tokens.json` | Every design token (colours per theme, type, spacing, radius, sizes, shadow). Generate the real theme files from this, never by hand. |
| `design-system/tokens.css` | The same tokens as CSS custom properties. Theme = `data-theme="dark"` (Night), `"rose"` (Rose) or `"light"` (Day). |
| `design-system/components/bundle.js` + `bundle.css` | A working **reference implementation** of every screen in React + CSS. It shows exact layout, sizes, states and behaviour. Port it; don't ship it. |
| `design-system/components/index.d.ts` | Props for every component, as documentation. |
| `design-system/components/<Name>/README.md` | Per-component rules: what it shows, its states, its gestures. |
| `design-system/components/<Name>/preview.html` | The design tool's preview snippets. They need its environment to run; use `preview/` instead. |
| `preview/index.html` | **Open this in a browser.** All ten screens, live and interactive, with a Night / Rose / Day switch. Works offline (the font falls back to the system mono if offline). |
| `screenshots/{night,rose,day}/` | PNGs of every screen in every theme (2× scale). The visual target. |
| `wallpapers/` | Lumen's default wallpaper in its three theme variants, as SVG and as 1080×2400 PNG (the Pixel 6a's resolution). |

## The screens

1. **Lock**: centred clock, notification counts (never content), torch / fingerprint / camera.
2. **Lock · PIN**: PIN pad that rises from the bottom.
3. **Home**: clock, favourite apps at the bottom, slim A–Z rail on the right.
4. **Home · rail peek**: scrubbing the rail shows that letter's apps beside your thumb.
5. **Home · volume OSD**: "Volume : 80%" pop-up by the volume keys.
6. **Launcher · Apps**: swipe up from the bottom centre; rofi-style list, search, tabs.
7. **Launcher · Run**: a real terminal.
8. **Launcher · Files**: recent files.
9. **Control panel**: swipe up from the bottom-left; quick-settings layout with sliders and toggles.
10. **Notifications**: swipe up from the bottom-right; newest at the bottom, Do not disturb, Clear all.

## Themes and wallpaper

- Three themes from one token set: **Night** (mint on near-black, the default), **Rose** (pink on deep teal) and **Day** (light).
- The **default wallpaper** is the dusk landscape in `wallpapers/`. It follows the theme: switching Night / Rose / Day in Settings recolours it.
- A picture the user chooses in Settings replaces it on home; the lock screen can have its own picture. Clearing the choice brings the default back.
