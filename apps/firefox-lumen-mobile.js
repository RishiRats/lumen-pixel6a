// Lumen: make desktop Firefox usable on a phone panel.
//
// Measured on device: without touch events Firefox treats a touch drag as a
// mouse drag, which selects text instead of scrolling -- that is the "finicky,
// at most it highlights" behaviour. Without text-input-v3 it never asks the
// compositor for a keyboard, so tapping a text box did nothing. And a desktop
// user agent gets desktop pages laid out for 540 CSS pixels, which is why
// everything looked tiny.
pref("dom.w3c_touch_events.enabled", 1);
pref("apz.allow_zooming", true);
pref("apz.allow_double_tap_zooming", true);
pref("widget.wayland.text-input-v3.enabled", true);
pref("general.useragent.override", "Mozilla/5.0 (Android 14; Mobile; rv:140.0) Gecko/140.0 Firefox/140.0");
// Bigger than a desktop: the panel is 540 logical px wide, so Firefox's own
// UI and page text are both scaled up (2.5 device px per CSS px on top of the
// output's scale 2, plus page zoom).
pref("layout.css.devPixelsPerPx", "3.05");
pref("zoom.defaultPercent", 150);
pref("gfx.webrender.software", true);   // no GPU for clients yet (llvmpipe)
pref("browser.sessionstore.resume_from_crash", false);
