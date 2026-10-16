The picture behind home and the lock screen. By default it's Lumen's dusk landscape, which follows the theme; pass `src` to show the user's own picture instead.

- **Default:** the dusk landscape (sky, moon, stars, three ridges), drawn from `wall-sky`, `wall-glow`, `wall-moon`, `wall-far`, `wall-mid`, `wall-near` and `wall-star`. Switching the theme in Settings (Night, Rose, Day) recolours it immediately: mint dusk, rose dusk, pale day.
- **Custom:** when the user picks a picture in Settings, `src` comes from the keys GNOME Settings writes: `org.gnome.desktop.background picture-uri` (or `picture-uri-dark` in a dark theme) for home, and `org.gnome.desktop.screensaver picture-uri` for the lock screen. Clearing the picture (or choosing "Lumen default") brings the dusk landscape back.
- Either way it lays the `shade` fade on top (from the bottom up to mid-screen, and a band under the status bar), so the clock and favourites stay readable.
