# Security

## Positioning
"A hardened, privacy-respecting Linux phone OS." **Do not** claim it is more secure than Android or GrapheneOS — on Pixel hardware, GrapheneOS is ahead (verified boot, Titan M2, Android's app sandbox). Our strengths are a small, auditable, immutable userland, no Google services, and strong app isolation.

## Assets to protect
- User data at rest (messages, files, credentials)
- Messaging content and metadata
- Integrity of the system image
- Location and device identifiers

## Adversaries in scope
- Malicious or compromised apps / websites
- Network attackers (hostile Wi-Fi, passive surveillance)
- Opportunistic physical access (lost/stolen phone, powered off)

## Out of scope / accepted risks
- Attackers with persistent physical access and forensic tooling against a powered-on device
- Vulnerabilities in closed vendor blobs inside the Halium container
- Baseband/modem firmware
- Unpatched vendor kernel after Google's end of support (believed ~mid-2027, verify)

## Controls

| Control | Mitigates | Stage | Status |
|---|---|---|---|
| OSTree immutable read-only root | Persistence of malware in system files; bad updates (rollback) | 3 | Planned |
| LUKS encryption of user data | Data theft from a powered-off device | 3 | Planned |
| Flatpak + portals | App access to user files, devices, other apps | 4 | Planned |
| Isolated web-app profiles | Cross-site/app data leakage | 4 | Planned |
| AppArmor profiles on system services | Compromised service escalating | 3 | Planned |
| hardened_malloc | Heap memory-corruption exploits | 3 | Planned |
| KSPP kernel config options | Kernel exploit hardening | 3 | Planned |
| nftables default-deny inbound | Network-exposed services | 3 | Planned |
| Self-hosted Matrix bridges | Third-party access to bridged messages | 4 | Planned |
| Custom AVB key + dm-verity, relocked bootloader | Tampered boot chain / evil-maid | 6 | Stretch |
| Lock screen authenticates via PAM; no app content or notification text shown when locked unless user opts in | Shoulder-surfing, access to a locked phone | 5c | **Partial** — the shell locks on the power key and on idle, and checks the account password through PAM (`login` service). In the new shell the lock screen is drawn by the compositor itself, above every layer: while it is up no app surface is rendered and no input reaches one, so it is a real lock rather than an overlay a client could draw over. The gesture strip is disabled while locked and the panels refuse to open whatever asks them -- an end-to-end test caught the control panel and the notification panel opening *under* the lock screen, which would have handed anyone holding the phone the Wi-Fi and airplane switches, a screenshot button and the full text of every notification. Notifications on it are **counts only** — sender and how many, never summary or body (`notificationCounts()` in `Main.qml`) — with no way to expand them, so there is nothing to opt out of yet. Built without PAM the shell says so on the lock screen and refuses to unlock. |
| Compositor restricts privileged Wayland protocols (screen capture, input injection, global shortcuts, layer-shell) to the shell and approved system components; screen capture via portal with user consent | Apps spying on other apps / keylogging | 5a | Planned |
| On-screen keyboard runs inside the trusted shell; no network access | Keystroke exfiltration | 5c | **Done (spike)** — the keyboard is part of the shell (`Keyboard.qml`), not a client, so keystrokes never leave the compositor process. It types by synthesising key events on the seat, which means the shell can inject input into any client by construction: that power now exists and must stay inside the shell (DECISIONS 031). |
| Live-tile D-Bus API: own apps only, per-app access, content length/size limits | Spoofed or malicious tile content | 5d | Planned |
| Notification server is the shell's own, on the app session bus | Apps spoofing system notifications; notification text reaching other apps | 5c | **Partial** — the shell owns `org.freedesktop.Notifications` (DECISIONS 033), so notifications never pass through a third-party daemon. It does not yet distinguish a system notification from an app's, and the app name it displays is whatever the app claims. |

## Known weaknesses (be upfront about these)
1. **Vendor kernel and blobs** — closed, downstream, and eventually unpatched. They set the security ceiling.
2. **No Titan M2 integration** — disk encryption keys aren't hardware-backed; weaker against brute force on a seized device than stock Android.
3. **Matrix bridges break end-to-end encryption at the bridge.** Messages are decrypted and re-encrypted there. Only acceptable if the bridge is self-hosted on infrastructure the user controls.
4. **Unofficial clients** (bridges) carry a small account-ban risk with Meta and Discord.
5. **The custom shell is new, unaudited privileged code.** As the compositor and lock screen, a bug in it can expose every app's input and display. Keep it small, review auth and input code carefully, and prefer reusing proven components (PAM, Lomiri's greeter patterns) over writing them.
6. **The lock screen still has no rate limiting.** It authenticates through PAM and shows only
   notification counts, but a wrong PIN costs an attacker nothing: there is no attempt throttling,
   no lockout and no wipe-on-failure, so a 4-digit PIN is worth about as much as the time it takes
   to tap 10,000 combinations. The screen is only blanked via the backlight -- the session
   underneath keeps running, and an attacker with the device and a USB cable still reaches the SSH
   login and a root shell, which is the real way in while this is a development image. Throttling
   belongs in `Authenticator`, not in QML, so the delay cannot be skipped by driving the compositor.
   Full-disk encryption (Stage 3) is what actually protects data at rest.
7. **Optional Android compatibility (if ever added)** would be the largest attack surface — must stay off by default, sandboxed, and started on demand.
8. **The Halium container shares the host pid namespace** (`lxc.namespace.clone = mnt uts net`, DECISIONS 022). It is not a sandbox: Android's `init` and every vendor HAL run as root in the host pid namespace, so they can see and signal host processes (including `lumen-shell`), and host processes can see and signal them. This is forced, not chosen — `mali_kbase` NULL-dereferences and oopses the kernel when a GPU client lives in a non-init pid namespace, so a private pid namespace makes the GPU unusable. It also has no ipc or user namespace. `USER_NS` is no longer the reason -- the kernel has had user namespaces since 2026-10-30 (DECISIONS 064) -- but `SYSVIPC` remains KMI poison on Tensor (DECISIONS 021), and the container's config has not been revisited since; giving it a user namespace is now possible and worth doing on its own merits. Mitigate with what is left: keep `mnt`/`uts`/`net` cloned, drop capabilities the container does not need (`sys_boot` is already dropped), confine it with AppArmor, and treat the container as a hostile-but-necessary root process rather than an isolated one. Revisiting requires building `mali_kbase` from source.

## Rules
- Any change affecting a control above must update this table.
- Signing keys and credentials never go in the repo.

## Closed: the WebKit sandbox is back on (2026-10-30)

From 2026-10-18 the shell passed `WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1` to
every app it launched, because the kernel had no `CONFIG_USER_NS`, bubblewrap
could not create a namespace, and GNOME Web could not open a page at all with
the sandbox on (DECISIONS 063). While that was true, a WebKit renderer
compromise was uncontained and web content ran with the privileges of a session
that runs as root.

**Fixed at the kernel, which is where it belonged.** `CONFIG_USER_NS=y` plus
`CONFIG_IPC_NS=y`/`CONFIG_POSIX_MQUEUE=y` are in `kernel/lumen_defconfig`,
verified KMI-clean against the stock vendor modules and flashed to `boot_a` on
2026-10-30 (DECISIONS 064, 066). The override is removed from `launcher.h`, and
Flatpak's bubblewrap sandbox works for the same reason.

**Do not reintroduce the variable to fix a browser problem.** If WebKit fails to
start a web process, the cause is now something else, and the sandbox is the one
thing standing between a renderer bug and a root session.
