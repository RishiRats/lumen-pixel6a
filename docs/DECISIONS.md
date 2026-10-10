# Decision log

Append new entries at the bottom. Format: number, date, decision, why, alternatives considered. Don't rewrite past entries — supersede them with a new one.

---

### 001 — Halium over mainline kernel (2026-10-09)
**Decision:** Use the Pixel 6a's downstream vendor kernel with Halium + libhybris.
**Why:** Gets working GPU, modem, audio, sensors via vendor blobs in weeks rather than years; vendor kernel has tuned power management; runtime overhead (~100–200 MB RAM, estimate) is negligible on a 6 GB device; maintainer already has kernel experience on this device.
**Alternatives:** Mainline kernel (cleaner, open drivers, modern kernel — but Tensor mainline support is limited and modem/camera effectively unreachable for a solo dev). Mainline pieces may be explored later as side projects.

### 002 — Debian base via Droidian tooling (2026-10-09)
**Decision:** Debian userland, reusing Droidian's build tooling and device-port template.
**Why:** Largest package base; Droidian has already solved most Halium-on-Debian problems.
**Alternatives:** Alpine (lighter, musl/OpenRC, but less Halium tooling to reuse).

### 003 — Phoc + forked Phosh for the UI (2026-10-09) — SUPERSEDED by 008
**Decision:** Phoc compositor; fork and restyle Phosh.
**Why:** Polished mobile shell from day one; GNOME mobile apps integrate cleanly. Lighter than full GNOME.
**Alternatives:** Full GNOME (too heavy), fully custom shell on wlroots (more control, much more work — possible later), Plasma Mobile (heavier), Sxmo (minimal but not the target look).

### 004 — No Waydroid in the default image (2026-10-09)
**Decision:** Drop Waydroid by default; rely on native Linux apps, web apps, and Matrix bridges.
**Why:** Waydroid is the largest attack surface and costs ~1–1.5 GB RAM (estimate) plus battery; it still can't run Play Integrity apps (Wallet, most banking).
**Open:** Whether to offer an optional, off-by-default, sandboxed compatibility mode, or adopt Android Translation Layer (ATL) once mature. Revisit after Stage 4.

### 005 — Tap to pay is out of scope (2026-10-09)
**Decision:** No NFC payments, by any route.
**Why:** Requires Visa/Mastercard token-requestor certification and issuer agreements; Waydroid route also fails (Play Integrity, no NFC passthrough). Recommended workaround for users: a payment-capable watch or ring.

### 006 — Unified messaging via self-hosted Matrix bridges (2026-10-09)
**Decision:** One Matrix client as the default messaging app, with self-hosted mautrix bridges for WhatsApp, Instagram/Messenger, Discord, Telegram, Signal. Teams stays a separate web app.
**Why:** Biggest single fix for the app gap; self-hosting avoids trusting a third party with decrypted messages.
**Alternatives:** Beeper (easier, but trusts their infrastructure), Ferdium-style tabbed wrappers (desktop only, heavy).

### 007 — Reuse over reinvention (2026-10-09)
**Decision:** Prefer existing open-source components at every layer; no custom app framework or SDK.
**Why:** Solo maintainer; the project's value is integration, hardening and polish.

### 008 — Full custom Metro-style ("tile UI") shell (2026-10-10)
**Decision:** Replace the Phosh-fork plan with a full custom shell in Qt/QML inspired by the Windows Phone / Lumia design language. The shell is also the Wayland compositor. Stock Phoc + Phosh is kept only as a temporary bring-up shell for Stage 2 hardware validation.
**Why:** Gives the OS a distinctive identity; flat tile design suits a lightweight OS; QML is well suited to the motion (tilt, turnstile, tile flips) that defines the style; the shell must be the compositor to animate app windows.
**Base:** Qt Wayland Compositor preferred; Mir + QML (Lomiri's approach) is the alternative. **To be confirmed by the Stage 0 nested prototype spike** — update this entry with the result.
**Costs accepted:** Stage 5 becomes the largest piece of work in the project; the shell must reimplement lock screen, notifications, action center and keyboard integration that Phosh provided; GTK/libadwaita apps won't look fully native; the shell is new privileged code (see SECURITY.md).
**Constraints:** use the design language only — no Microsoft assets or Segoe UI (use Selawik); don't use the name "Metro"; live tiles fed by the OS, never dependent on app developers.
**Alternatives:** Hybrid (keep Phosh, replace only the home screen — faster but limited motion and inconsistent feel); retheme Phosh (quickest, doesn't feel like the target design).

### 009 — OS name: Lumen (2026-10-10)
**Decision:** The OS is called **Lumen**. Lowercase `lumen` is used in package, binary and service names (e.g. `lumen-shell`).
**Why:** Short and easy to say. It nods to Lumia without using any Microsoft mark, and "light" suits a lightweight OS.
**Alternatives:** MetroOS (rejected: "Metro" is the name Microsoft dropped after a trademark dispute with Metro AG, and CLAUDE.md forbids it), TileOS, Pivot, Turnstile, Panorama.
**To verify:** check for existing projects or trademarks named Lumen in software/OS before public launch, and pick a distinctive repo/domain name (e.g. `lumen-os`).
