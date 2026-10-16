# Prompt for Claude Code

Paste this into Claude Code from the root of the Lumen OS repository, with this `lumen-shell-handoff/` folder copied into the repo (for example at `docs/lumen-shell-handoff/`).

---

I'm building **Lumen Shell**, the phone shell for my Linux OS, **Lumen OS**, on a Pixel 6a (Halium-based). The full design handoff is in `docs/lumen-shell-handoff/`.

Before writing any code:

1. Read `docs/lumen-shell-handoff/README.md`, then `BUILD_BRIEF.md`, then `design-system/README.md` (the brand book) and every `design-system/components/*/README.md`.
2. Open `preview/index.html` in a browser (or read `design-system/components/bundle.js` and `bundle.css`) and look at `screenshots/`. The React code there is a **reference implementation** of the design. Port its layout, sizes, states and behaviour; don't ship React.
3. Look through this repo and tell me what already exists: compositor, session setup, any shell code, packaging, and how the system image is built.
4. Propose the stack (the brief suggests Phoc + GTK 4 + gtk4-layer-shell, in Rust or C) and a file layout. **Wait for my OK before building.**

Then build milestone by milestone, as listed in `BUILD_BRIEF.md`. After each one:

- generate the theme stylesheets from `design-system/tokens.json` (never hand-copy values)
- compare the result against `screenshots/<theme>/` in Night, Rose and Day
- run the acceptance checks at the end of the brief
- tell me what works, what doesn't, and what you need me to test on the device.

Rules: reuse existing Linux services (NetworkManager, BlueZ, UPower, PipeWire/WirePlumber, logind, PAM, fprintd, VTE, GSettings). Nothing on the lock screen may show notification content. The terminal never runs as root. No blur. If something can't work on Halium (for example the fingerprint sensor, or `ext-session-lock-v1` missing from the compositor), stop and tell me rather than faking it.
