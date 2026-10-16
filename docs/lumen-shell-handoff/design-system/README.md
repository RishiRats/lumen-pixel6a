The shell of Lumen OS: a riced Linux phone shell, built for thumbs. Lumen Shell looks like a good Arch rice (one mono font, solid dark panels, waybar-style modules, rofi-style menus with a filled accent selection) and works like a phone: one app at a time, full screen, a home of favourite apps with a clean A–Z rail, a launcher with a real terminal, and every panel coming up from the bottom edge.

## Principles

1. **Everything comes from the bottom.** The bottom edge is split in thirds: swipe up from the left for the `ControlPanel`, from the centre for the `Launcher`, from the right for the `NotificationPanel`. Nothing is pulled down from the top, because the top of a phone is out of thumb reach.
2. **Bottom-up.** Every list and panel is anchored to the bottom and grows upwards. Favourites sit just above the gesture strip, the newest notification is the lowest card, the best search match sits right above the search field, and terminal output scrolls up from the prompt. The controls you reach for most (toggles, search, tabs, the prompt, Do not disturb, Clear all, the PIN pad) are in each screen's bottom rows. Empty space is always at the TOP.
3. **Home is your favourites.** Home shows the clock, your favourite apps and a slim `AppRail`. Every other app is one scrub of the rail (a small peek panel beside your thumb) or one swipe up to the `Launcher`.
4. **One default wallpaper, three moods.** Lumen's default wallpaper is the dusk landscape (sky, moon, stars, three ridges). It follows the theme setting: Night, Rose or Day. Switching the theme in Settings recolours it on the spot. If you pick your own picture in Settings, that replaces it on home (and the lock picture on the lock screen); clearing it brings the default back.
5. **Solid, not glass.** Panels are flat `panel` colour with a 1px `border` and `shadow-float`. There is no blur anywhere: it's cheaper on the GPU, crisper, and panel text doesn't depend on the wallpaper.
6. **One font.** Everything is JetBrains Mono. Hierarchy comes from size and weight, not from mixing families.
7. **Accent means on or selected.** `accent` fills an on toggle, the selected launcher row (rofi-style), the active tab, the slider fill, the switch, the OSD icon, the fingerprint ring and the focus ring. Don't use it as decoration.
8. **Thumb-sized.** Everything you tap has a hit area of at least `touch-min` (48px). Toggles are `toggle-h` (56px); PIN keys are `key-size` (64px).
9. **The rice is the tokens.** A new look means new token values, never edited components. Night (mint), Rose (pink on teal) and Day are three rices built from the same tokens.

## Content fundamentals

- Short, plain, sentence case: "Battery at 9%", "No notifications", "Enter PIN". No "!!" and no shouting caps; the one exception is the small "CRITICAL" tag.
- Status values follow the rice convention, `Label : value` or icon + value: "Volume : 80%", wifi icon + "oasis", battery icon + "82%".
- Toggle subtitles say the state in words: "oasis", "Balanced", "Until 07:00", "Off".
- App tags are lowercase and path-like, in the `tag` style: `~/mail`, `~/signal`, `~/power`, `~/term`. File hints are real paths: `~/Documents`.
- The terminal prompt is `user@pixel ~ ❯`. Errors read like a shell: "lumen: command not found: foo".
- Buttons are verbs: "Open", "Clear all", "Power off". No "OK". Placeholder text is "Search...".
- The lock screen never shows notification content, only the app and a count: "Messages · 2 new".
- No emoji anywhere. Icons are the built-in `Icon` set; inline glyphs are plain Unicode (`· ❯ ⌫ +`).

## Visual foundations

**Wallpaper.** `Wallpaper` shows the picture from Settings: `org.gnome.desktop.background picture-uri` (`picture-uri-dark` in a dark theme) behind home, and `org.gnome.desktop.screensaver picture-uri` behind the lock screen. GNOME Settings writes exactly these keys, so changing the wallpaper there changes it here. By default, and whenever no custom picture is set, it draws Lumen's dusk landscape from `wall-sky`, `wall-glow`, `wall-moon`, `wall-far`, `wall-mid`, `wall-near` and `wall-star`. Because those are theme tokens, the default wallpaper changes with the theme (Night, Rose, Day) with no separate image per theme to manage. On any picture it lays the `shade` fade on top (from the bottom up to mid-screen, plus a band under the status bar), so the clock, favourites and lock-screen text stay readable on a bright photo.

**Surfaces.** Every shell surface is `panel` with a `border`. Things on a panel (off toggles, slider tracks, notification cards, round buttons, the search field, the terminal input, PIN keys, glyph squares) are `tile`, and their pressed state is `tile-press`. Behind an open panel, home dims under `scrim`.

**Colour.** `ink` reads at ≥10:1 and `ink-muted` at ≥5.4:1 on base, panel, tile and tile-press in all three themes; `accent`, `amber`, `danger` and `info` are all text-safe (≥4.8:1) on every surface. Text on a filled colour uses its `on-…` token. `amber` means "needs attention soon" (power saver, mic in use). `danger` means critical (≤10% battery, a critical notification, power off, terminal errors) and always comes with a word. `border` is decoration only; any border you must see to use a control is `outline` (≥3.3:1).

**Selection, rofi-style.** The selected row in `Launcher` and the rail's peek is a filled `accent` bar with `on-accent` text and an inverted glyph square. Typed letters are marked in `accent` in the other rows.

**Focus ring:** 2px (`stroke-active`) solid `accent`, offset 2px.

**Type.** One family, `mono` (JetBrains Mono, from Google Fonts), tabular numbers everywhere: `lock-clock` 88/700 centred on the lock screen; `display` 56/700 for the home clock; `title` 16/700 for panel headers; `pin` 16/500 for favourites; `label` 14/600; `app` 14/500 for launcher rows; `body` 13/400; `module` 13/500 for status values; `term` 12.5/400 for the terminal; `tag` 11.5/500 for tags, times and hints.

**Spacing and shape.** 4px base. Panels sit `edge` (10px) from the screen edge with `space-4` padding. Corners are moderate: panels and the PIN pad `radius-lg` (16px); cards, buttons and the OSD `radius-md` (12px); rows, tabs, glyphs, the search field and the terminal input `radius-sm` (8px); toggles, sliders, switches, status pills, PIN keys and the fingerprint ring `radius-pill`.

**Motion.** Panels follow your finger up from the corner they came from, then settle in ~220ms with a small overshoot (`cubic-bezier(.2,.9,.3,1.15)`). Switching launcher tabs cross-fades the body in 160ms; the tabs and search row never move. Unlocking fades the lock screen out while home rises 16px into place (240ms). The PIN pad rises from the bottom like a panel. The rail peek appears in 120ms and follows the thumb letter by letter; favourites fade to 30% behind it. The OSD fades in, holds about 1.5 s, and fades out. With reduced motion, use a plain 120ms fade. No looping animation.

## Gestures

| Gesture | Where | Does |
| --- | --- | --- |
| Touch | the fingerprint ring on the lock screen | Unlock (under-display sensor) |
| Tap | the fingerprint ring | PIN pad |
| Swipe up | left third of the bottom edge | `ControlPanel` |
| Swipe up | centre of the bottom edge | `Launcher` (Apps tab) |
| Swipe up | right third of the bottom edge | `NotificationPanel` |
| Touch and slide | the A–Z rail on home's right edge | Peek at that letter's apps; lift and tap one to open |
| Tap outside | an open rail peek | Closes it |
| Tap a tab | the launcher's bottom row | Apps / Run (terminal) / Files |
| Swipe down | any open panel | Closes it |
| Long-press | a favourite / an app in the launcher | Remove or reorder / add to favourites |
| Volume / brightness keys | hardware | `Osd` on the right edge |
| Swipe sideways | a notification | Dismiss |
| Long-press | a quick toggle | Opens that setting (same as its arrow) |

## Layout

- Portrait: `StatusBar` (display only) at the top, the app full-screen, the gesture strip (`gesture-h`) at the bottom with three handles; the one in use lights in `accent`.
- Lock: `lock-clock` centred in the top third with date and weather; at the bottom, notification counts stacked upwards, then torch (left), the fingerprint ring (centre, over the sensor) and camera (right). The status bar drops its clock pill, since the big clock is right there.
- Home: the clock top-left in `display` with date and weather under it; 4–7 `Favorites` at the bottom in `pin` type with 32px square glyphs; the `AppRail` pill on the right edge, level with the favourites and reaching up into thumb range. Nothing else.
- Launcher: Apps / Run / Files tabs as the bottom row, the search field (or the terminal prompt) right above them, results or output growing upwards.
- The `Osd` appears on the right edge, level with the volume keys.
- Panels anchor to their own side at up to `panel-max` (400px). On a portrait phone that's the full width, so you tell them apart by where they come from and what's in them; in landscape they really sit left and right.
- New notifications arrive as `Notification` banners from the bottom-right, where the panel that holds them lives.

## Iconography

`Icon` is the built-in set: 24-unit grid, 2px round strokes, `currentColor`, single colour, 18px by default (14px in status modules and file rows, 30px in the fingerprint ring, 34px in the OSD). It's a small starter set drawn for this shell. When a full set arrives (one outline family at the same stroke weight), add it as an asset group and keep the same rules. No emoji, no multicolour icons.

## Components

`Shell`, `LockScreen`, `Wallpaper`, `Favorites`, `AppRail`, `StatusBar` and `Osd` (the phone); `ControlPanel`, `QuickToggle`, `Slider`, `NotificationPanel`, `Notification`, `Launcher` and `Terminal` (panels); `Switch`, `Button` and `Icon` (controls). All are React 18 components on `window.Lumen`; see each card for props.
