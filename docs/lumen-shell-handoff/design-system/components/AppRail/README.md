A slim A–Z rail on home's right edge. Scrub it to peek at the apps for a letter, without leaving home.

- Provide `apps` (`{name, hint?, glyph?}`; defaults to every installed app), `onOpen(app)`, `onPeek(open)`. `letter` and `frozen` set a starting state for previews.
- At rest it's a solid `panel` pill (`rail-w`, 28px, with a 50px-wide touch strip) showing only the letters that have apps, in `ink-muted`. It reads on any wallpaper.
- Touch and slide: the letter under your thumb fills `accent`, its neighbours lean out slightly, and a small panel opens beside the rail with that letter's apps. Its first app is selected rofi-style and it stays level with your thumb. Favourites dim to 30% behind it.
- Lift and the peek stays: tap an app to open it, or tap anywhere else to close. For anything typed, swipe up from the centre for `Launcher`.
